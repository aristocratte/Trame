import type { Parameters } from "../../bridge.ts";
import { MachineFile } from "../machines/file.ts";
import { nameFlaw, numberFlaw } from "../machines/naming.ts";
import { keyLines, readKeys } from "../machines/options/keys.ts";
import type { Machine } from "../proxmox/cluster.ts";
import { changeBetween } from "../proxmox/configuration/change.ts";
import { Configuration } from "../proxmox/configuration/configuration.ts";
import { container, settings } from "../proxmox/configuration/settings.ts";
import { Store } from "../store.ts";
import { encrypted } from "./password.ts";
import { placeOf, type Source } from "./systems/offers.ts";

type Kind = Machine["kind"];
/** What was filled in for a system, to tell it from what the person has chosen. */
type Beginning = { source: Source | undefined; proposal: Configuration };
/** @property node the host it will live on @property number as it is typed @property password root's, in a container @property keys those that open a container for root, one a line, as in `.pub` files */
export type DraftState = { kind: Kind; node: string; number: string; password: string; keys: string; startsAfter: boolean; beginnings: Partial<Record<Kind, Beginning>> };

/** Why it cannot be asked for yet. `access`: nobody could get in. */
export type Lack = { is: "system" | "name" | "disk" | "longerPassword" | "access" } | { is: "number"; flaw: string };
/** Proxmox refuses a password with fewer characters. */
export const shortestPassword = 5;
/** What both kinds call the same, besides their name. */
const shared = ["description", "onboot", "protection", "startup", "tags"];

/** A machine being prepared. Nothing reaches the server before it is asked for as a whole. */
export class Draft {
  readonly state = new Store<DraftState>({ kind: "container", node: "", number: "", password: "", keys: "", startsAfter: true, beginnings: {} });
  /** One for each kind: trying the other loses nothing. Its options are set on the same pages as those of a machine that exists. */
  readonly files: Record<Kind, MachineFile> = { container: new MachineFile(new Configuration()), virtualMachine: new MachineFile(new Configuration()) };

  learn(news: Partial<DraftState>): void {
    this.state.set({ ...this.state.get(), ...news });
  }
  get file(): MachineFile {
    return this.files[this.state.get().kind];
  }
  get name(): string {
    return this.file.configuration.get(settings.name(this.state.get().kind));
  }
  /** Nothing when nothing has been chosen, or for a virtual machine that starts from nothing. */
  get source(): Source | undefined {
    const { kind, beginnings } = this.state.get();
    return beginnings[kind]?.source;
  }
  /** Whether what it starts from has been chosen, if only nothing. */
  get hasBegun(): boolean {
    const { kind, beginnings } = this.state.get();
    return beginnings[kind] !== undefined;
  }
  /** Whether somebody has put something of their own in it. What is filled in by itself can be filled in again. */
  get isWorthKeeping(): boolean {
    const { password, beginnings } = this.state.get(), spelled = ({ options }: Configuration) => JSON.stringify(Object.entries(options).filter(([, value]) => value !== undefined).sort());
    return !!password || (["container", "virtualMachine"] as const).some(kind => spelled(this.files[kind].configuration) !== spelled(beginnings[kind]?.proposal ?? new Configuration()));
  }

  /** The name, and what both kinds call the same, go along. */
  change(kind: Kind): void {
    const before = this.state.get().kind, old = this.files[before].configuration;
    if (kind === before) return;
    this.files[kind].edit(configuration => shared.reduce((configuration, option) => configuration.withOption(option, old.options[option]), configuration.with(settings.name(kind), old.get(settings.name(before)))));
    this.learn({ kind });
  }

  /** @param proposal the options that go well with this system. Those the person has changed since the last one stay as they are. */
  begin(source: Source | undefined, proposal: Configuration): void {
    const { kind, beginnings } = this.state.get(), other = beginnings[kind === "container" ? "virtualMachine" : "container"]?.proposal;
    // What both kinds share has come along from the other one, where it was proposed too.
    const before = beginnings[kind]?.proposal ?? new Configuration(Object.fromEntries(shared.flatMap(option => { const value = other?.options[option]; return value === undefined ? [] : [[option, value]]; })));
    this.files[kind].edit(configuration => [...new Set([...Object.keys(before.options), ...Object.keys(proposal.options)])].reduce((next, option) => (configuration.options[option] === before.options[option] ? next.withOption(option, proposal.options[option]) : next), configuration));
    this.learn({ beginnings: { ...beginnings, [kind]: { source, proposal } } });
  }

  /** As the pages of a machine take it. */
  get machine(): Machine {
    const { kind, node, number } = this.state.get(), { configuration } = this.file, name = this.name;
    return {
      id: Number(number) || 0, node, kind, name: name || "Nouvelle machine", state: { is: "stopped" }, tags: [], lock: undefined,
      limits: { cores: threadsIn(configuration, kind), memory: configuration.get(settings.memory), disk: 0 },
    };
  }

  lack(others: Machine[]): Lack | undefined {
    const { kind, number, password, keys } = this.state.get(), { configuration } = this.file, isContainer = kind === "container", flaw = numberFlaw(number, others);
    if (isContainer && !this.source) return { is: "system" };
    if (!this.name) return { is: "name" };
    if (flaw) return { is: "number", flaw };
    if (!isContainer) return undefined;
    if (!configuration.options.rootfs) return { is: "disk" };
    if (password && password.length < shortestPassword) return { is: "longerPassword" };
    return password || readKeys(keys) || (configuration.get(container.hasConsole) && configuration.get(container.consoleMode) === "shell") ? undefined : { is: "access" };
  }

  /** What is asked of Proxmox: a machine with all its options at once. Nothing as long as something is lacking. */
  async order(others: Machine[]): Promise<Parameters | undefined> {
    const { kind, number, password, keys, startsAfter } = this.state.get(), { configuration } = this.file, { source } = this;
    if (this.lack(others)) return undefined;
    const { values } = changeBetween(new Configuration(), configuration), common: Parameters = { ...values, vmid: String(Number(number)), ...(startsAfter ? { start: "1" } : {}) };
    if (kind === "container") {
      const lines = keyLines(keys);
      // Said in both cases, for what goes without saying has changed with version 9.
      return { ...common, ostemplate: placeOf(source!), unprivileged: configuration.get(container.isUnprivileged) ? "1" : "0", ...(password ? { password } : {}), ...(lines.length ? { "ssh-public-keys": lines.join("\n") } : {}) };
    }
    // Proxmox encrypts a password that changes, not one that comes with a new machine: it would stay readable, and cloud-init would misread some. Windows has to read the one it is given.
    const secret = values.cipassword;
    return secret && !configuration.get(settings.system).startsWith("w") && !/^\$([156]|2[ay])(\$.+){2}/.test(secret) ? { ...common, cipassword: await encrypted(secret) } : common;
  }
}

/** 0 for a container that has all those of its host. */
export function threadsIn(configuration: Configuration, kind: Kind): number {
  const cores = configuration.get(settings.cores);
  return kind === "container" ? (cores ?? 0) : (cores ?? 1) * Number(configuration.options.sockets ?? 1);
}

/** What Proxmox will be given for a name, however people write it: a space becomes a dash, and an accent goes. */
export const tidyName = (typed: string): string => typed.normalize("NFD").replace(/\p{M}/gu, "").split(/[_\s]+/).filter(Boolean).join("-");
/** The system of a container cannot start with a longer one. */
const longestName = 63;
export function newNameFlaw(typed: string): string | undefined {
  const name = tidyName(typed);
  if (!name || (name.length <= longestName && !nameFlaw(name))) return undefined;
  if (/[^a-z0-9.-]/i.test(name)) return "Des lettres, des chiffres et des tirets";
  if (name.length > longestName) return `${longestName} caractères au plus`;
  // On the way to `web-2`.
  return /[-.]$/.test(name) && !nameFlaw(name.slice(0, -1)) ? "Une lettre ou un chiffre doit suivre" : "Une lettre ou un chiffre au début et à la fin";
}

/** The public keys that opened the last container. Anybody may read them: they are offered for the next one. */
export const keysOfLastTime = { get: (): string => localStorage.getItem("newMachine.keys") ?? "", keep: (keys: string): void => localStorage.setItem("newMachine.keys", keys) };
