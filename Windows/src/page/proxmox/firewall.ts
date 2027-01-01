import * as v from "valibot";
import type { Parameters } from "../../bridge.ts";
import { attempt, type Link, Unread } from "../servers/link.ts";
import { pathOf } from "./calls.ts";
import type { Machine } from "./cluster.ts";
import { type Change, changeBetween } from "./configuration/change.ts";
import { Configuration } from "./configuration/configuration.ts";
import { Fields } from "./configuration/fields.ts";
import { spellings, whole } from "./configuration/setting.ts";
import { flag, number, text } from "./loose.ts";

/** `group`: a security group of the cluster, inserted whole. `forward`: what a host only hands on, from one of its networks to another, which only the firewall made with nftables looks at. */
export type Direction = "in" | "out" | "forward" | "group";

/** What a rule can do without, under the name Proxmox gives it. */
const optional = ["macro", "proto", "source", "sport", "dest", "dport", "iface", "log", "comment", "icmp-type"] as const;
/**
 * `macro` is a ready-made service, `SSH`, and sets the protocol and the ports. `iface` is `net0`, or `vmbr0` for a host. Without a `log`, nothing is written down. `icmp-type` is the only message it is about.
 * @property place from 0: Proxmox knows a rule by nothing else
 * @property action `ACCEPT`, `DROP`, `REJECT`, or the name of a security group
 */
export type Rule = { place: number; direction: Direction; action: string; isOn: boolean } & { [Field in (typeof optional)[number]]?: string | undefined };
export const newRule = (rule: Partial<Rule> = {}): Rule => ({ place: 0, direction: "in", action: "ACCEPT", isOn: true, ...rule });

/** A name for one address, usable in the rules. */
export type Alias = { name: string; address: string; comment: string };
/** @property isExcluded taken out of the set rather than put in */
export type Entry = { address: string; isExcluded: boolean; comment: string };
/** A name for several, usable in the rules as `+name`. */
export type AddressSet = { name: string; comment: string; entries: Entry[] };
export type Group = { name: string; comment: string; rules: Rule[] };

/** One firewall: that of the whole server, of a host or of a machine. Of a group, only the rules mean anything. */
export type Firewall = {
  options: Configuration;
  /** In the order they are tried: the first that matches decides. */
  rules: Rule[];
  aliases: Alias[];
  sets: AddressSet[];
  /** One for each part, by its path, so that two people can change different parts at once. */
  digests: Record<string, string>;
  /** Proxmox filters nothing anywhere while the firewall of the datacenter is off, which is how it is installed. Nothing when this account may not see it. */
  isServerOn: boolean | undefined;
};
export const noFirewall: Firewall = { options: new Configuration(), rules: [], aliases: [], sets: [], digests: {}, isServerOn: undefined };

/** What a firewall stands in front of, or the rules several of them share. */
export type Place = { is: "server" } | { is: "host"; node: string } | { is: "machine"; machine: Pick<Machine, "node" | "kind" | "id"> } | { is: "group"; name: string };

/** Nothing when there is no such part: a host uses the names of the datacenter, a group is nothing but rules, and only a host and a machine keep a journal. */
function pathIn(place: Place, part: string[]): string[] | undefined {
  const [kind] = part, hasNames = kind === "aliases" || kind === "ipset";
  switch (place.is) {
    case "server": return kind === "log" ? undefined : ["cluster", "firewall", ...part];
    case "host": return hasNames ? undefined : ["nodes", place.node, "firewall", ...part];
    case "machine": return [...pathOf(place.machine), "firewall", ...part];
    case "group": return kind === "rules" ? ["cluster", "firewall", "groups", place.name, ...part.slice(1)] : undefined;
  }
}

const maybe = v.nullish(text);
const RuleEntry = v.looseObject({ pos: number, type: v.picklist(["in", "out", "forward", "group"]), action: text, enable: v.nullish(number, 0), ...Object.fromEntries(optional.map(name => [name, maybe])) });
const readRules = (entries: unknown): Rule[] =>
  v.parse(v.array(RuleEntry), entries).map(({ pos, type, action, enable, ...fields }) => {
    const told = Object.fromEntries(optional.flatMap(name => (typeof fields[name] === "string" ? [[name, fields[name]]] : [])));
    // Written down or not, nothing is logged.
    if (told.log === "nolog") delete told.log;
    return { place: pos, direction: type, action, isOn: enable > 0, ...told };
  }).sort((a, b) => a.place - b.place);
const Aliases = v.array(v.object({ name: text, cidr: text, comment: v.nullish(text, "") })), Sets = v.array(v.object({ name: text, comment: v.nullish(text, "") }));
const Entries = v.array(v.object({ cidr: text, nomatch: v.nullish(flag, false), comment: v.nullish(text, "") }));

/** The options carry their digest, and a list repeats its own in every entry. An empty list has none. */
const digestIn = (answer: unknown): string | undefined => {
  const holder = Array.isArray(answer) ? answer[0] : answer, digest = typeof holder === "object" && holder && "digest" in holder ? holder.digest : undefined;
  return typeof digest === "string" ? digest : undefined;
};

const Options = v.record(v.string(), v.nullish(v.pipe(v.union([v.string(), v.number(), v.boolean()]), v.transform(value => (typeof value === "boolean" ? (value ? "1" : "0") : String(value))))));
function readOptions(answer: unknown): Configuration {
  const { digest: _, ...options } = v.parse(Options, answer), told = Object.fromEntries(Object.entries(options).filter((entry): entry is [string, string] => entry[1] != null));
  // Put up for a minute, see `raise`: Proxmox gives the time it was put up at.
  if (Number(told.enable) > 1) told.enable = "1";
  return new Configuration(told);
}

export async function readingFirewall(link: Link, place: Place): Promise<Firewall> {
  const digests: Record<string, string> = {};
  const read = async <Value>(part: string[], understand: (answer: unknown) => Value, none: Value): Promise<Value> => {
    const path = pathIn(place, part);
    return path ? link.get(path, answer => {
      const digest = digestIn(answer);
      if (digest) digests[part.join("/")] = digest;
      return understand(answer);
    }) : none;
  };
  const [options, rules, aliases, named] = await Promise.all([
    read(["options"], readOptions, new Configuration()), read(["rules"], readRules, []),
    read(["aliases"], answer => v.parse(Aliases, answer).map(({ name, cidr, comment }): Alias => ({ name, address: cidr, comment })), []), read(["ipset"], answer => v.parse(Sets, answer), []),
  ]);
  const sets = await Promise.all(named.map(async ({ name, comment }): Promise<AddressSet> => ({ name, comment, entries: await read(["ipset", name], answer => v.parse(Entries, answer).map(({ cidr, nomatch, comment }) => ({ address: cidr, isExcluded: nomatch, comment })), []) })));
  return { options, rules, aliases, sets, digests, isServerOn: place.is === "server" ? options.get(wall.isOn) : place.is === "group" ? undefined : await isServerOn(link) };
}
const isServerOn = (link: Link): Promise<boolean | undefined> =>
  link.get(["cluster", "firewall", "options"], answer => readOptions(answer).get(wall.isOn)).catch((error: unknown) => {
    // An account can look after one machine without seeing the datacenter.
    if (error instanceof Unread && error.refusal.kind === "forbidden") return undefined;
    throw error;
  });

/** The ready-made services Proxmox knows, by name. */
export const readingMacros = (link: Link): Promise<{ name: string; summary: string }[]> =>
  link.get(["cluster", "firewall", "macros"], answer => v.parse(v.array(v.object({ macro: text, descr: v.nullish(text, "") })), answer).map(({ macro, descr }) => ({ name: macro, summary: descr })).sort((a, b) => a.name.localeCompare(b.name, "fr", { numeric: true })));

/** The security groups of the cluster, with their rules. */
export const readingGroups = async (link: Link): Promise<Group[]> => {
  const groups = await link.get(["cluster", "firewall", "groups"], answer => v.parse(v.array(v.object({ group: text, comment: v.nullish(text, "") })), answer));
  return Promise.all(groups.map(async ({ group, comment }) => ({ name: group, comment, rules: await link.get(["cluster", "firewall", "groups", group], readRules) })));
};

export const addGroup = async (link: Link, name: string, comment: string): Promise<void> => void (await link.send("POST", ["cluster", "firewall", "groups"], { group: name, ...said("comment", comment) }));
/** The rules that use it follow its new name. */
export const renameGroup = async (link: Link, old: string, name: string, comment: string): Promise<void> => void (await link.send("POST", ["cluster", "firewall", "groups"], { group: name, rename: old, comment }));
/** Proxmox only lets go of an empty one: its rules go first, from the last. */
export async function removeGroup(link: Link, name: string): Promise<void> {
  const path = ["cluster", "firewall", "groups", name], rules = await link.get(path, readRules);
  for (const { place } of rules.toReversed()) await link.send("DELETE", [...path, String(place)]);
  await link.send("DELETE", path);
}

/** The address each host goes by, `192.168.1.125`. Whatever the rules say, Proxmox lets in the network it stands in. */
export const readingHostAddresses = (link: Link): Promise<Record<string, string>> =>
  link.get(["cluster", "status"], answer => Object.fromEntries(v.parse(v.array(v.object({ type: text, name: text, ip: maybe })), answer).flatMap(({ type, name, ip }) => (type === "node" && ip ? [[name, ip]] : []))));

/** What became of putting up the firewall of the whole server. `shutUsOut`: no new connection came through any more, and it is down again. `unwatched`: the service that would take it down again is not running on this host, and nothing was tried. */
export type Raising = { is: "up" } | { is: "shutUsOut" } | { is: "unwatched"; node: string };
/**
 * Puts the firewall of the whole server up, the way Proxmox means it to be done from afar: for a minute first, then for good once somebody has come in.
 * @param nodes every host
 * @param isRehearsed whether to begin with that minute. The firewall made with nftables does not know about it.
 */
export async function raiseFirewall(link: Link, nodes: string[], isRehearsed: boolean): Promise<Raising> {
  const options = ["cluster", "firewall", "options"];
  if (isRehearsed) for (const node of nodes) if ((await link.get(["nodes", node, "services", "pve-firewall", "state"], answer => v.parse(v.object({ state: text }), answer).state)) !== "running") return { is: "unwatched", node };
  // Proxmox writes the time down in place of a number above 1, filters at once, and forgets it all a minute later.
  await link.send("PUT", options, { enable: isRehearsed ? "2" : "1" });
  // Once more: a line can fail for other reasons, and the minute is not over.
  if (!(await link.knock()) && !(await link.knock())) {
    // The line that is open may still get through. Otherwise the minute ends without us, when there is one.
    const answer = await attempt(() => link.send("PUT", options, { delete: "enable" }));
    if ("refusal" in answer && !isRehearsed) throw new Unread(answer.refusal);
    return { is: "shutUsOut" };
  }
  if (isRehearsed) await link.send("PUT", options, { enable: "1" });
  return { is: "up" };
}

/** One change to a firewall, applied at once. Proxmox puts a new rule first. It does not follow a new name into the rules that use the old one. */
export type WallChange =
  | { is: "options"; change: Change }
  | { is: "addRule" | "replaceRule"; rule: Rule }
  | { is: "moveRule"; from: number; to: number }
  | { is: "removeRule"; place: number }
  | { is: "addAlias"; alias: Alias }
  | { is: "replaceAlias"; name: string; alias: Alias }
  | { is: "removeAlias" | "removeSet"; name: string }
  | { is: "addSet"; name: string; comment: string }
  | { is: "renameSet"; name: string; to: string; comment: string }
  | { is: "addAddress"; entry: Entry; set: string }
  | { is: "removeAddress"; address: string; set: string };

const ruleParameters = (rule: Rule, isReplacing: boolean): Parameters => {
  // An emptied text field is not set, and neither is a kind of ICMP message once the rule is about something else.
  const isSet = (name: (typeof optional)[number]) => !!rule[name] && (name !== "icmp-type" || ["icmp", "icmpv6", "ipv6-icmp"].includes(rule.proto ?? "")), absent = optional.filter(name => !isSet(name));
  return {
    type: rule.direction, action: rule.action, enable: rule.isOn ? "1" : "0", ...Object.fromEntries(optional.filter(isSet).map(name => [name, rule[name]!])),
    // A rule that replaces another also names what it does without, or the old values stay.
    ...(isReplacing && absent.length ? { delete: absent.join(",") } : {}),
  };
};
const said = (name: string, value: string): Parameters => (value ? { [name]: value } : {});

/** @property guarded the part Proxmox compares with its digest: it compares nothing when something is added, or when a whole set goes */
function requestOf(change: WallChange): { method: "POST" | "PUT" | "DELETE"; part: string[]; parameters?: Parameters; guarded?: string } {
  switch (change.is) {
    case "options": return { method: "PUT", part: ["options"], guarded: "options", parameters: { ...change.change.values, ...(change.change.removals.length ? { delete: change.change.removals.join(",") } : {}) } };
    case "addRule": return { method: "POST", part: ["rules"], parameters: ruleParameters(change.rule, false) };
    case "replaceRule": return { method: "PUT", part: ["rules", String(change.rule.place)], guarded: "rules", parameters: ruleParameters(change.rule, true) };
    // Proxmox puts it before the rule that is there now, and counts the one that leaves.
    case "moveRule": return { method: "PUT", part: ["rules", String(change.from)], guarded: "rules", parameters: { moveto: String(change.to > change.from ? change.to + 1 : change.to) } };
    case "removeRule": return { method: "DELETE", part: ["rules", String(change.place)], guarded: "rules" };
    case "addAlias": return { method: "POST", part: ["aliases"], parameters: { name: change.alias.name, cidr: change.alias.address, ...said("comment", change.alias.comment) } };
    case "replaceAlias": return { method: "PUT", part: ["aliases", change.name], guarded: "aliases", parameters: { cidr: change.alias.address, comment: change.alias.comment, ...(change.alias.name === change.name ? {} : { rename: change.alias.name }) } };
    case "removeAlias": return { method: "DELETE", part: ["aliases", change.name], guarded: "aliases" };
    case "addSet": return { method: "POST", part: ["ipset"], parameters: { name: change.name, ...said("comment", change.comment) } };
    // Under the same name, only the comment changes. Left out, it would stay as it was.
    case "renameSet": return { method: "POST", part: ["ipset"], guarded: "ipset", parameters: { name: change.to, rename: change.name, comment: change.comment } };
    case "removeSet": return { method: "DELETE", part: ["ipset", change.name], parameters: { force: "1" } };
    case "addAddress": return { method: "POST", part: ["ipset", change.set], parameters: { cidr: change.entry.address, ...(change.entry.isExcluded ? { nomatch: "1" } : {}), ...said("comment", change.entry.comment) } };
    case "removeAddress": return { method: "DELETE", part: ["ipset", change.set, change.address], guarded: `ipset/${change.set}` };
  }
}

/** @param digests those of the firewall on screen: without them, a rule that somebody else has just added would have its neighbour changed or removed */
export async function changeFirewall(link: Link, place: Place, change: WallChange, digests: Record<string, string>): Promise<void> {
  const { method, part, parameters = {}, guarded } = requestOf(change), path = pathIn(place, part), digest = guarded && digests[guarded];
  if (path) await link.send(method, path, { ...parameters, ...(digest ? { digest } : {}) });
}
/** A change of options, from what they were. */
export const optionsChange = (before: Configuration, after: Configuration): WallChange => ({ is: "options", change: changeBetween(before, after) });

/** What a change makes of a firewall, the way Proxmox does it. */
export function changed(firewall: Firewall, change: WallChange): Firewall {
  const placed = (rules: Rule[]) => ({ ...firewall, rules: rules.map((rule, place) => ({ ...rule, place })) }), { rules, aliases, sets } = firewall;
  const inSet = (name: string, edit: (entries: Entry[]) => Entry[]) => ({ ...firewall, sets: sets.map(set => (set.name === name ? { ...set, entries: edit(set.entries) } : set)) });
  switch (change.is) {
    case "options": return { ...firewall, options: [...Object.entries(change.change.values), ...change.change.removals.map(option => [option, undefined] as const)].reduce((options, [option, value]) => options.withOption(option, value), firewall.options) };
    case "addRule": return placed([change.rule, ...rules]);
    case "replaceRule": return placed(rules.map((rule, place) => (place === change.rule.place ? change.rule : rule)));
    case "moveRule": {
      const rule = rules[change.from];
      return rule ? placed(rules.toSpliced(change.from, 1).toSpliced(change.to, 0, rule)) : firewall;
    }
    case "removeRule": return placed(rules.toSpliced(change.place, 1));
    case "addAlias": return { ...firewall, aliases: [...aliases, change.alias] };
    case "replaceAlias": return { ...firewall, aliases: aliases.map(alias => (alias.name === change.name ? change.alias : alias)) };
    case "removeAlias": return { ...firewall, aliases: aliases.filter(({ name }) => name !== change.name) };
    case "addSet": return { ...firewall, sets: [...sets, { name: change.name, comment: change.comment, entries: [] }] };
    case "renameSet": return { ...firewall, sets: sets.map(set => (set.name === change.name ? { ...set, name: change.to, comment: change.comment } : set)) };
    case "removeSet": return { ...firewall, sets: sets.filter(({ name }) => name !== change.name) };
    case "addAddress": return inSet(change.set, entries => [...entries, change.entry]);
    case "removeAddress": return inSet(change.set, entries => entries.filter(({ address }) => address !== change.address));
  }
}

/** Something that came to a firewall, as its journal tells it. @property chain the list of rules that decided: `PVEFW-HOST-IN`, `tap110i0-IN` @property isByPolicy no rule was about it @property port nothing for what has none, like a ping */
export type LogEntry = { line: number; at: number; chain: string; action: string; isByPolicy: boolean; source: string; destination: string; transport: string; port: number | undefined };

/** `109 6 veth109i0-IN 31/Dec/2026:14:39:51 +0100 policy DROP: IN=fwbr109i0 … SRC=192.168.1.20 DST=192.168.1.74 … PROTO=TCP SPT=51234 DPT=22 …`. Nothing for what the service says about itself. */
export function readLogLine(line: number, text: string): LogEntry | undefined {
  const parts = text.match(/^\d+ \d+ (\S+) (\d+)\/(\w{3})\/(\d{4}):(\d\d:\d\d:\d\d) ([+-]\d\d)(\d\d) (policy )?(ACCEPT|DROP|REJECT): (.*)$/);
  if (!parts) return undefined;
  const [, chain = "", day, month, year, time, hours, minutes, policy, action = "", said = ""] = parts, fields = new Map<string, string>();
  // What a refusal quotes comes last, between brackets, under the same names.
  for (const [, name = "", value = ""] of said.matchAll(/(\w+)=(\S*)/g)) if (!fields.has(name)) fields.set(name, value);
  const source = fields.get("SRC"), destination = fields.get("DST"), transport = fields.get("PROTO")?.toLowerCase(), port = fields.get("DPT");
  if (!source || !destination || !transport) return undefined;
  return { line, at: Date.parse(`${day} ${month} ${year} ${time} ${hours}${minutes}`) / 1000, chain, action, isByPolicy: !!policy, source, destination, transport, port: port ? Number(port) : undefined };
}

const Lines = v.array(v.object({ n: number, t: v.nullish(text, "") }));
/** Every line from a place on. @param after where the last reading ended, nothing for the last lines @returns `end` where this one does */
export async function readingLog(link: Link, place: Place, after: number | undefined): Promise<{ entries: LogEntry[]; end: number }> {
  const path = pathIn(place, ["log"]);
  if (!path) return { entries: [], end: 0 };
  const read = (start: number) => link.get(path, answer => v.parse(Lines, answer), { start: String(start), limit: "1000" });
  let lines = await read(after ?? 0), start = after ?? 0;
  // The journal starts again from nothing every night.
  if (after && lines[0]?.t === "no content") [lines, start] = [await read(0), 0];
  // Only its end matters at first. Proxmox does not say how long it is where we can hear it.
  while (after === undefined && lines.length === 1000) {
    const next = await read(start + 1000);
    if (next[0]?.t === "no content" || !next.length) break;
    [lines, start] = [next, start + 1000];
  }
  // Proxmox makes this line up when there is none.
  if (lines[0]?.t === "no content") return { entries: [], end: start };
  return { entries: lines.flatMap(({ n, t }) => readLogLine(n, t) ?? []).slice(-300), end: lines.at(-1)?.n ?? start };
}

const { text: words, flag: on, maybeCount } = spellings, log = (option: string) => whole(option, "nolog", words);
/** How much the journal may take in, so that a flood of packets does not fill the disk: `enable=1,rate=1/second,burst=5`. */
export type LogLimit = { isOn: boolean; lines: number; unit: "second" | "minute" | "hour" | "day"; burst: number };

/** What can be set on a firewall. Some options only exist for a machine, for a host or for the whole server. */
export const wall = {
  /** Of a machine, and of the whole server. */
  isOn: whole("enable", false, on),
  /** Of a host: it is filtered as soon as the whole server is, unless it is written that it is not. */
  isHostFiltered: whole("enable", true, on),
  /** `ACCEPT`, `DROP`, `REJECT`: what happens when no rule matches. Of a machine, and of the whole server. */
  incomingPolicy: whole("policy_in", "DROP", words), outgoingPolicy: whole("policy_out", "ACCEPT", words),
  /** `ACCEPT` or `DROP`, of the whole server since 8.3. Only the firewall made with nftables looks at it. */
  forwardedPolicy: whole("policy_forward", "ACCEPT", words),
  /** `nolog`, `info`, `warning`, `err`… Of a machine and of a host. */
  incomingLog: log("log_level_in"), outgoingLog: log("log_level_out"),
  /** Of a machine, like those after it. The documentation says that it is off unless it is written, and the code of Proxmox only stops it for a written `0`. */
  allowsDHCP: whole("dhcp", true, on), allowsRouterAdvertisement: whole("radv", false, on),
  /** Drops what does not come from the card's own hardware address, or from the addresses given to it. */
  filtersHardwareAddresses: whole("macfilter", true, on), filtersAddresses: whole("ipfilter", false, on),
  /** Of a machine and of a host. */
  allowsNeighborDiscovery: whole("ndp", true, on),
  /** Of a host, like those after it. Holds back whoever opens connections by the hundred without ever using them. */
  resistsFloods: whole("protection_synflood", false, on), floodRate: whole("protection_synflood_rate", null, maybeCount), floodBurst: whole("protection_synflood_burst", null, maybeCount),
  /** Drops what pretends to come from a broadcast address, or combinations of flags no real program sends. */
  stopsSmurfs: whole("nosmurfs", true, on), stopsImpossibleFlags: whole("tcpflags", false, on),
  allowsInvalidPackets: whole("nf_conntrack_allow_invalid", false, on), logsConnections: whole("log_nf_conntrack", false, on),
  /** The newer firewall of Proxmox, since 8.2. */
  usesNftables: whole("nftables", false, on),
  forwardedLog: log("log_level_forward"), smurfLog: log("smurf_log_level"), impossibleFlagsLog: log("tcp_flags_log_level"),
  /** `ftp,sip`: protocols whose second connection is let through with the first. */
  connectionHelpers: whole("nf_conntrack_helpers", "", words), mostConnections: whole("nf_conntrack_max", null, maybeCount),
  /** In seconds. */
  idleConnectionLife: whole("nf_conntrack_tcp_timeout_established", null, maybeCount), halfOpenConnectionLife: whole("nf_conntrack_tcp_timeout_syn_recv", null, maybeCount),
  /** Of the whole server: also filters what is not IP, between the machines. */
  filtersFrames: whole("ebtables", true, on),
  logLimit: whole<LogLimit>("log_ratelimit", { isOn: true, lines: 1, unit: "second", burst: 5 }, {
    read: text => {
      const fields = Fields.read(text), [lines, unit = "second"] = (fields.get("rate") ?? "1/second").split("/");
      return { isOn: (fields.get("enable") ?? fields.get() ?? "1") !== "0", lines: Number(lines) || 1, unit: (["second", "minute", "hour", "day"] as const).find(name => name.startsWith(unit)) ?? "second", burst: Number(fields.get("burst") ?? 5) };
    },
    write: ({ isOn, lines, unit, burst }) => `enable=${isOn ? 1 : 0},rate=${lines}/${unit},burst=${burst}`,
  }),
};
