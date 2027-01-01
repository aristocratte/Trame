import * as v from "valibot";
import { attempt, type Link, Unread } from "../servers/link.ts";
import { taskIn } from "./calls.ts";
import { compareVersions, sourceOf } from "./debian.ts";
import { flag, text } from "./loose.ts";
import { readTasks } from "./tasks.ts";

/** A package of a host that something newer exists for. @property name `libssl3` @property summary what it is, in the English of its authors @property origin who makes it: `Proxmox`, `Debian`, `Tailscale` @property installed nothing for one that comes along with another: each kernel is a package of its own */
export type Update = { name: string; summary: string; origin: string; installed: string | undefined; available: string };
/** A new kernel only runs once the host has restarted. */
export const isKernel = ({ name }: Pick<Update, "name">): boolean => /^(pve|proxmox)-kernel-\d/.test(name);
/** Packages made of the same source: they change together, and for the same reasons. The one the others are named after comes first. */
export type Family = [lead: Update, ...others: Update[]];
/** Of those that are there already. */
export const installedOf = (family: Family): string | undefined => family.find(({ installed }) => installed)?.installed;

/** `systemd` is in the name of `libsystemd0` and `libpam-systemd`: the family is known by that name. */
function ordered(packages: Update[]): Family {
  const renown = ({ name }: Update) => { const root = name.replace(/^lib/, "").replace(/[\d.-]+$/, ""); return packages.filter(other => other.name !== name && other.name.includes(root)).length; };
  return packages.toSorted((a, b) => renown(b) - renown(a) || Number(a.name.startsWith("lib")) - Number(b.name.startsWith("lib")) || a.name.length - b.name.length || (a.name < b.name ? -1 : 1)) as Family;
}
/**
 * Proxmox does not say what a package is made of. Two that come from the same place, and go from the same version to the same version, have never been two things.
 * One that is new goes with those that reach its version: a kernel comes with the package that asks for it.
 */
export const familiesOf = (updates: Update[]): Family[] =>
  [...Map.groupBy(updates, ({ origin, available }) => `${origin}\n${available}`).values()].flatMap(reaching => {
    const steps = Map.groupBy(reaching, ({ installed }) => installed), news = steps.get(undefined), [only] = [...steps].filter(([installed]) => installed !== undefined);
    return steps.size === 2 && news && only ? [ordered([...only[1], ...news])] : [...steps.values()].map(ordered);
  }).sort(([a], [b]) => (a.name < b.name ? -1 : 1));

const apt = (node: string, ...rest: string[]) => ["nodes", node, "apt", ...rest];
const Updates = v.array(v.object({ Package: text, Title: v.nullish(text, ""), Origin: v.nullish(text, ""), OldVersion: v.nullish(text), Version: text }));
/** As of the last search. */
export const readingUpdates = (link: Link, node: string): Promise<Update[]> => link.get(apt(node, "update"), answer => v.parse(Updates, answer).map(({ Package: name, Title: summary, Origin: origin, OldVersion, Version }) => ({ name, summary, origin, installed: OldVersion || undefined, available: Version })));
/** Asks every source what it has. A host also does it by itself, once a day. @returns the task */
export const searchUpdates = async (link: Link, node: string): Promise<string> => taskIn(await link.send("POST", apt(node, "update")));
/** When the last search that went well ended, whoever asked for it. Nothing when the host remembers none. */
export const readingLastSearch = (link: Link, node: string): Promise<number | undefined> => link.get(["nodes", node, "tasks"], answer => readTasks(answer).find(({ outcome }) => outcome?.is === "succeeded")?.endedAt, { typefilter: "aptupdate", limit: "20" });

/** What has changed in a package, version by version, the last one first. Empty when the same source was only built again. */
export type Changelog = { version: string; date: number | undefined; /** @property depth 0 for a change, 1 for what it is made of */ changes: { depth: 0 | 1; text: string }[] }[];
/** The flaws it closes, by the number everybody knows them by: `CVE-2026-1234`. In the order they are told. */
export const flawsIn = (changelog: Changelog): string[] => [...new Set(changelog.flatMap(({ changes }) => changes.flatMap(({ text }) => text.match(/CVE-\d{4}-\d{4,}/g) ?? [])))];
/**
 * Reads the format of Debian:
 *
 *     openssl (3.0.22-1~deb12u2) bookworm-security; urgency=medium
 *
 *       * Fix out of bounds read
 *         in the parser (CVE-2026-1234).
 *
 *      -- Somebody <somebody@debian.org>  Mon, 24 Aug 2026 11:08:11 +0200
 */
export function readChangelog(text: string): Changelog {
  const entries: Changelog = [];
  /** Whether a line goes on with the change above it. */
  let goesOn = false;
  for (const line of text.split("\n")) {
    const version = line.match(/^[a-z0-9][a-z0-9+.-]* \(([^)\s]+)\)[^;]*;/)?.[1];
    if (version) { entries.push({ version, date: undefined, changes: [] }); goesOn = false; continue; }
    // Before the first one, apt may say something of its own.
    const entry = entries.at(-1), words = line.trim(), last = entry?.changes.at(-1);
    if (!entry) continue;
    if (line.startsWith(" -- ")) {
      const date = Date.parse(line.match(/\d{1,2} [A-Z][a-z]{2} \d{4} [\d:]{8}(?: [+-]\d{4})?/)?.[0] ?? "");
      entry.date = Number.isNaN(date) ? undefined : date / 1000;
    } else if (!words || !line.startsWith(" ")) goesOn = false;
    else {
      const [, mark, item] = words.match(/^([*+-]) +(.+)$/) ?? [];
      if (item) entry.changes.push({ depth: mark === "*" ? 0 : 1, text: item });
      else if (goesOn && last) last.text += ` ${words}`;
      else entry.changes.push({ depth: 0, text: words });
      goesOn = true;
    }
  }
  return entries;
}
/** Those that are newer than what is installed. */
export function newsIn(entries: Changelog, family: Family): Changelog {
  const installed = installedOf(family), start = entries.findIndex(({ version }) => version === sourceOf(family[0].available));
  // Some packages are not numbered like their source, and a new one has nothing before it: only the last entry is about them for sure.
  if (!installed || start < 0) return entries.slice(0, 1);
  const end = entries.findIndex(({ version }, index) => index >= start && compareVersions(version, sourceOf(installed)) <= 0);
  return entries.slice(start, end < 0 ? undefined : end);
}
/** What has changed since the version that is installed. The host asks whoever makes the package: it takes a second or two. */
export async function readingChangelog(link: Link, node: string, family: Family): Promise<Changelog> {
  // That of a signed kernel only says that it was signed: the one it was made from is beside it.
  const storytellers = [...family.filter(own => isKernel(own) && own.name.endsWith("-signed")).map(({ name }) => name.replace(/-signed$/, "")), family[0].name];
  let refusal = "";
  for (const name of storytellers) {
    const told = await link.get(apt(node, "changelog"), answer => v.parse(v.nullish(text, ""), answer), { name, version: family[0].available }), entries = readChangelog(told);
    if (entries.length) return newsIn(entries, family);
    // The words of apt then come in place of the changelog, with its code at the end: `RC: 100`.
    refusal = told.replace(/\s*RC: \d+\s*$/, "");
  }
  throw new Unread({ kind: "rejected", message: refusal });
}

/** The versions of what Proxmox is made of, on one host. @property version nothing when it should be there and is not @property running what runs at this moment, for the two that say it */
export type Component = { name: string; version: string | undefined; running: string | undefined };
/** @property runningKernel the one it has started with: `6.8.12-4-pve` */
export type Software = { components: Component[]; runningKernel: string | undefined };
const Versions = v.array(v.object({ Package: text, OldVersion: v.nullish(text), CurrentState: v.nullish(text), RunningKernel: v.nullish(text), ManagerVersion: v.nullish(text) }));
export const readingSoftware = (link: Link, node: string): Promise<Software> => link.get(apt(node, "versions"), answer => {
  const entries = v.parse(Versions, answer);
  // `Version`, left out here, is what could be installed.
  return { components: entries.map(({ Package: name, OldVersion, CurrentState, RunningKernel, ManagerVersion }) => ({ name, version: CurrentState === "Installed" ? (OldVersion ?? undefined) : undefined, running: RunningKernel ?? ManagerVersion ?? undefined })), runningKernel: entries.find(({ RunningKernel }) => RunningKernel)?.RunningKernel ?? undefined };
});
/** The newest kernel, when it is installed and the host still runs an older one: `6.8.12-43-pve`. */
export function waitingKernel({ components, runningKernel }: Software): string | undefined {
  const [newest] = components.flatMap(({ name, version }) => (version && name.match(/^(?:pve|proxmox)-kernel-(\d+\.\d+\.\d+-\d+-pve)(?:-signed)?$/)?.[1]) || []).sort((a, b) => compareVersions(b, a));
  return runningKernel && newest && compareVersions(runningKernel, newest) < 0 ? newest : undefined;
}
/** As people paste it when they ask for help: `pve-manager: 8.4.21 (running version: 8.4.21/2606ac850d46da29)`. */
export const reportOf = ({ components }: Software): string => components.map(({ name, version, running }) => `${name}: ${version ?? "not correctly installed"}${running ? (name === "proxmox-ve" ? ` (running kernel: ${running})` : ` (running version: ${running})`) : ""}`).join("\n");

/** One line of the files of `/etc/apt`, or one paragraph. @property index its rank in the file, from 0 @property origin `Debian`, `Proxmox`. Nothing when Proxmox does not know who it is @property remarks what Proxmox finds wrong with it */
export type Source = { file: string; index: number; addresses: string[]; suites: string[]; components: string[]; isOn: boolean; origin: string | undefined; remarks: string[] };
/** A source of Proxmox itself. @property handle `no-subscription`, `ceph-squid-enterprise` @property isOn nothing when no file says anything about it */
export type Offer = { handle: string; isOn: boolean | undefined };
/** Where a host gets its packages. Goes back with a change, so that Proxmox refuses it if the files have been changed since. @property unreadable files that make no sense: nothing they say is used @property skipped those apt leaves aside because of their name, which is how one is put away: `ceph.list.before-20260914` */
export type Sources = { sources: Source[]; offers: Offer[]; unreadable: { path: string; reason: string }[]; skipped: string[]; digest: string };
/** Without one, it turns down whoever asks, and the whole search fails with it. */
export const needsSubscription = ({ addresses }: Source): boolean => addresses.some(address => URL.parse(address)?.hostname === "enterprise.proxmox.com");
export const isCeph = ({ handle }: Offer): boolean => handle.startsWith("ceph-");
/** Whether something newer of Proxmox itself can come from one of them. */
export const bringsProxmox = ({ offers }: Sources): boolean => offers.some(offer => offer.isOn && !isCeph(offer));
/** The one that brings the same without a subscription. */
const freeHandle = (handle: string) => (handle === "enterprise" ? "no-subscription" : handle.replace(/-enterprise$/, "-no-subscription"));

const words = v.nullish(v.array(text), []), Files = v.object({
  files: v.array(v.object({ path: text, repositories: v.array(v.object({ URIs: words, Suites: words, Components: words, Enabled: flag })) })), errors: v.array(v.object({ path: text, error: text })), digest: text,
  infos: v.array(v.object({ path: text, index: text, kind: text, message: v.nullish(text, "") })), "standard-repos": v.array(v.object({ handle: text, status: v.nullish(flag) })),
});
export const readingSources = (link: Link, node: string): Promise<Sources> => link.get(apt(node, "repositories"), answer => {
  const { files, errors, digest, infos, "standard-repos": offers } = v.parse(Files, answer);
  // Said apart from the sources, about the one of that rank in that file.
  const said = (path: string, index: number, ...kinds: string[]) => infos.filter(info => info.path === path && Number(info.index) === index && kinds.includes(info.kind)).map(({ message }) => message);
  return {
    sources: files.flatMap(({ path, repositories }) => repositories.map(({ URIs, Suites, Components, Enabled }, index): Source => ({ file: path, index, addresses: URIs, suites: Suites, components: Components, isOn: Enabled, origin: said(path, index, "origin").find(name => name && name !== "Other"), remarks: said(path, index, "warning", "ignore-pre-upgrade-warning") }))),
    offers: offers.map(({ handle, status }) => ({ handle, isOn: status ?? undefined })), unreadable: errors.filter(({ error }) => error !== "invalid extension").map(({ path, error }) => ({ path, reason: error })), skipped: errors.filter(({ error }) => error === "invalid extension").map(({ path }) => path), digest,
  };
});
export const turnSource = async (link: Link, node: string, { file, index }: Source, isOn: boolean, { digest }: Sources): Promise<void> => void (await link.send("POST", apt(node, "repositories"), { path: file, index: String(index), enabled: isOn ? "1" : "0", digest }));
/** One that is written and switched off is switched on again. */
export const addSource = async (link: Link, node: string, handle: string): Promise<void> => void (await link.send("PUT", apt(node, "repositories"), { handle }));
/** From the sources that ask for a subscription to those that bring the same without one. These are there before the others go: the host is never left without any. */
export async function leaveSubscription(link: Link, node: string): Promise<void> {
  const { offers, sources } = await readingSources(link, node);
  for (const { handle, isOn } of offers) if (isOn && handle.endsWith("enterprise")) await addSource(link, node, freeHandle(handle));
  for (const _ of sources) {
    // Each change makes what was read before out of date.
    const known = await readingSources(link, node), source = known.sources.find(source => source.isOn && needsSubscription(source));
    if (!source) return;
    await turnSource(link, node, source, false, known);
  }
}

/** Whether what Proxmox is paid for on this host is in order. Nothing when nobody can tell. */
export async function readingSubscriptionState(link: Link, node: string): Promise<boolean | undefined> {
  const answer = await attempt(() => link.get(["nodes", node, "subscription"], answer => v.parse(v.object({ status: text }), answer).status.toLowerCase() === "active"));
  return "value" in answer ? answer.value : undefined;
}
