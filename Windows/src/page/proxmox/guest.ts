import * as v from "valibot";
import type { Link } from "../servers/link.ts";
import { askAgent, isNobody, pathOf } from "./calls.ts";
import type { Machine, Usage } from "./cluster.ts";
import { number, text } from "./loose.ts";

/** What can be seen inside a machine that is on. */
export type GuestReport = {
  /** `Debian GNU/Linux 13 (trixie)` */
  system: string | undefined;
  kernel: string | undefined;
  /** The shortest path first. */
  fileSystems: { path: string; kind: string; usage: Usage }[];
  /** Who is logged in, the first to have come first. In seconds. */
  sessions: { user: string; since: number }[];
  /** Of a container. */
  swap: Usage | undefined;
};

const Status = v.object({ swap: v.nullish(number, 0), maxswap: v.nullish(number, 0) });
const System = v.nullish(v.object({ "pretty-name": v.nullish(text), name: v.nullish(text), "kernel-release": v.nullish(text) }));
const FileSystems = v.nullish(v.array(v.object({ name: v.nullish(text), mountpoint: text, type: v.nullish(text, ""), "used-bytes": v.nullish(number), "total-bytes": v.nullish(number) })), []);
const Users = v.nullish(v.array(v.object({ user: text, "login-time": number })), []);

/** Discs, and the images Ubuntu keeps its applications in: always full, and nothing to do about it. */
const readOnly = new Set(["squashfs", "iso9660", "udf", "cdfs", "erofs"]);

/** Nothing when nobody inside answers: a virtual machine only says something through its guest agent. */
export async function askGuest(link: Link, machine: Machine): Promise<GuestReport | undefined> {
  const nothing: GuestReport = { system: undefined, kernel: undefined, fileSystems: [], sessions: [], swap: undefined };
  if (machine.kind === "container") {
    const { swap, maxswap } = await link.get([...pathOf(machine), "status", "current"], answer => v.parse(Status, answer));
    return { ...nothing, swap: maxswap > 0 ? { used: swap, total: maxswap } : undefined };
  }
  try {
    const system = v.parse(System, await askAgent(link, machine, "get-osinfo"));
    const fileSystems = v.parse(FileSystems, await askAgent(link, machine, "get-fsinfo")), sessions = v.parse(Users, await askAgent(link, machine, "get-users"));
    return { ...nothing, system: system?.["pretty-name"] ?? system?.name ?? undefined, kernel: system?.["kernel-release"] ?? undefined, fileSystems: shown(fileSystems), sessions: sessions.map(({ user, "login-time": since }) => ({ user, since })).sort((a, b) => a.since - b.since) };
  } catch (error) {
    if (isNobody(error)) return undefined;
    throw error;
  }
}

function shown(entries: v.InferOutput<typeof FileSystems>): GuestReport["fileSystems"] {
  const found = new Map<string, GuestReport["fileSystems"][number]>();
  for (const { name, mountpoint: path, type: kind, "used-bytes": used, "total-bytes": total } of entries ?? []) {
    // Nobody writes on the one its firmware starts from.
    if (readOnly.has(kind.toLowerCase()) || used == null || !total || path === "/boot/efi" || path === "/efi") continue;
    // One that is mounted in several places is listed as many times.
    const known = found.get(name ?? path);
    if (!known || known.path.length > path.length) found.set(name ?? path, { path, kind, usage: { used, total } });
  }
  return [...found.values()].sort((a, b) => a.path.length - b.path.length || (a.path < b.path ? -1 : 1));
}
