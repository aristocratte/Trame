import * as v from "valibot";
import type { Parameters } from "../../bridge.ts";
import type { Link } from "../servers/link.ts";
import { Fields } from "./configuration/fields.ts";

/** What holds for the whole server, and for all of them when there are several. Each option as Proxmox writes it: `bwlimit` → `clone=51200,restore=102400`. One that is not there is as usual, and one that nobody here knows stays as it was written. */
export type ServerOptions = Parameters;

/** Proxmox takes some options apart before it gives them. This puts them back together as it wants them sent. */
const written = (value: unknown): string | undefined => (value === null || value === undefined ? undefined : typeof value === "boolean" ? (value ? "1" : "0") : Array.isArray(value) ? value.join(";") : typeof value === "object" ? Object.entries(value).flatMap(([name, value]) => { const own = written(value); return own === undefined ? [] : [`${name}=${own}`]; }).join(",") : String(value));
export const readingServerOptions = (link: Link): Promise<ServerOptions> => link.get(["cluster", "options"], answer => Object.fromEntries(Object.entries(v.parse(v.record(v.string(), v.unknown()), answer)).flatMap(([name, value]) => { const own = written(value); return own === undefined || ["digest", "description", "allowed-tags"].includes(name) ? [] : [[name, own]]; })));
/** Only sends what is different. */
export async function changeServerOptions(link: Link, old: ServerOptions, options: ServerOptions): Promise<void> {
  const news = Object.fromEntries(Object.entries(options).filter(([name, value]) => old[name] !== value)), gone = Object.keys(old).filter(name => !(name in options)).sort();
  if (Object.keys(news).length || gone.length) await link.send("PUT", ["cluster", "options"], { ...news, ...(gone.length ? { delete: gone.join(",") } : {}) });
}
/** Whatever order they are in. */
export const areSameOptions = (one: ServerOptions, other: ServerOptions): boolean => Object.keys(one).length === Object.keys(other).length && Object.entries(one).every(([name, value]) => other[name] === value);
/** One option. An empty text takes it away. */
export const withOption = (options: ServerOptions, name: string, value: string): ServerOptions => { const { [name]: _, ...others } = options; return value ? { ...others, [name]: value } : others; };
/** One value inside an option: `next-id`, `lower`. */
export const fieldIn = (options: ServerOptions, option: string, field: string): string => Fields.read(options[option]).get(field) ?? "";
export const withField = (options: ServerOptions, option: string, field: string, value: string): ServerOptions => withOption(options, option, Fields.read(options[option]).with(field, value || undefined).text);

/** The lowest number a new machine is offered, and the highest. Proxmox writes the first that is too high. */
export const numbersOf = (options: ServerOptions): { first: number | null; last: number | null } => { const [first, last] = ["lower", "upper"].map(field => fieldIn(options, "next-id", field)); return { first: first ? Number(first) : null, last: last ? Number(last) - 1 : null }; };
export const withNumbers = (options: ServerOptions, { first, last }: { first: number | null; last: number | null }): ServerOptions => withField(withField(options, "next-id", "lower", first === null ? "" : String(first)), "next-id", "upper", last === null ? "" : String(last + 1));
/** The most that is read or written in a second, in KiB. Nothing when nothing holds it back. */
export const limitedWorks = ["clone", "move", "restore", "migration", "default"] as const;
export type LimitedWork = (typeof limitedWorks)[number];
export const limitOf = (options: ServerOptions, work: LimitedWork): number | null => { const limit = fieldIn(options, "bwlimit", work); return limit ? Number(limit) : null; };
/** How machines move from one host to another: whether they are encrypted on the way, and the network they take, `10.0.0.0/24`. Empty for the one the hosts know each other by. Proxmox wants the first to be able to write the second. */
export const wayOf = (options: ServerOptions): { isSafe: boolean; network: string } => ({ isSafe: fieldIn(options, "migration", "type") !== "insecure", network: fieldIn(options, "migration", "network") });
export const withWay = (options: ServerOptions, { isSafe, network }: { isSafe: boolean; network: string }): ServerOptions => withField(withField(options, "migration", "type", isSafe && !network ? "" : isSafe ? "secure" : "insecure"), "migration", "network", network);
/** What becomes of the machines that are always to run when their host is turned off. */
export const shutdownPolicies = ["conditional", "freeze", "failover", "migrate"] as const;
/** Shown to whoever is about to sign in to the web interface. */
export const greetingOf = (options: ServerOptions): string => { try { return new TextDecoder("utf-8", { fatal: true }).decode(Uint8Array.from(atob(options["consent-text"] ?? ""), letter => letter.charCodeAt(0))); } catch { return ""; } };
export const withGreeting = (options: ServerOptions, text: string): ServerOptions => withOption(options, "consent-text", text && btoa(String.fromCharCode(...new TextEncoder().encode(text))));

// How the tags of machines look in the web interface, and who may put them.

/** The first is its usual one: a small disc. */
export const tagShapes = ["circle", "dense", "full", "none"] as const;
export type TagShape = (typeof tagShapes)[number];
/** The colour of a tag that has one of its own, six digits of red, green and blue: `f2682a`. @property ink nothing for black or white, whichever is easier to read */
export type TagColor = { tag: string; ground: string; ink: string | undefined };
/** `web:f2682a;base:1f6feb:ffffff` */
export const tagColorsOf = (options: ServerOptions): TagColor[] => fieldIn(options, "tag-style", "color-map").split(";").flatMap(entry => { const [tag, ground, ink] = entry.split(":"); return tag && ground ? [{ tag, ground: ground.toLowerCase(), ink: ink?.toLowerCase() }] : []; });
export const withTagColors = (options: ServerOptions, colors: TagColor[]): ServerOptions => withField(options, "tag-style", "color-map", colors.map(({ tag, ground, ink }) => [tag, ground, ink].filter(Boolean).join(":")).join(";"));
/** Which tags somebody who does not run the server may put on a machine. `existing`: those that are on a machine already, and those of the list. */
export const tagFreedoms = ["free", "existing", "list", "none"] as const;
/** What Proxmox takes as a tag. */
export const isTag = (name: string): boolean => /^[a-z0-9_][a-z0-9_\-+.]*$/i.test(name);
