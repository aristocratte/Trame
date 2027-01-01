import * as v from "valibot";
import type { Carried, Parameters } from "../../bridge.ts";
import type { BackupOptions } from "../machines/jobs.ts";
import type { Link } from "../servers/link.ts";
import type { Machine } from "./cluster.ts";
import { number, text } from "./loose.ts";
import { readNotes, writeNotes } from "./notesTemplate.ts";
import type { Pool } from "./pools.ts";
import { readRetention, type Retention, writeRetention } from "./retention.ts";

/** `all`: those to come too. `pool`: whatever is in it when the time comes. */
export type Selection = { is: "all"; except: number[] } | { is: "only"; machines: number[] } | { is: "pool"; name: string };
/** How somebody is told of the result. `auto`: by mail when there are recipients, by the notifications of the server otherwise. */
export const notices = ["auto", "notification-system", "legacy-sendmail", "none"] as const;
/** How hard it works, and how long it waits. Nothing: what the host is set to. */
export type Effort = {
  /** KiB per second. 0 for no limit. */
  bandwidth: number | null;
  /** From 0, before everything else, to 7. 8 only works when the disk is idle. */
  diskPriority: number | null;
};
/** Backups the server makes by itself, when their time comes. */
export type BackupJob = {
  /** `backup-5e1f0c2a-77b1` */
  id: string;
  isOn: boolean;
  comment: string;
  machines: Selection;
  /** Only those of this host. Nothing: wherever they are. */
  node: string | undefined;
  /** `folder`: of the host. Only root can ask for one. */
  destination: { is: "storage" | "folder"; name: string };
  /** `mon..fri 02:30`: see `CalendarEvent`, and often `Rhythm`. */
  schedule: string;
  /** If the server was off when its time came, it runs as soon as the server is back. */
  catchesUp: boolean;
  /** When the job was read. Nothing for one that never comes round again. */
  nextRun: number | undefined;
  /** Nothing: what the storage says. */
  retention: Retention | undefined;
  mode: BackupOptions["mode"];
  compression: BackupOptions["compression"];
  /** With the variables of Proxmox, `{{guestname}}`, and on as many lines as it takes. */
  notes: string;
  /** Proxmox then never deletes what the job makes, whatever its retention. */
  isProtected: boolean;
  /** Files and folders left out of the backups of containers: `/var/cache/*` */
  skippedPaths: string[];
  notice: (typeof notices)[number];
  /** Mail addresses or accounts, for the notices sent by mail. */
  recipients: string;
  /** A program of the host, run at each step. */
  script: string;
  effort: Effort;
  /** What nothing here sets, as Proxmox writes it. */
  others: Parameters;
};
/** Like those made in the web interface. */
export const newJobID = (): string => `backup-${crypto.randomUUID().slice(0, 13)}`;

/** Whether it takes a machine when its time comes, as long as it is on. */
export function takes({ node, machines }: BackupJob, machine: Machine, pools: Pool[]): boolean {
  if (node && node !== machine.node) return false;
  return machines.is === "all" ? !machines.except.includes(machine.id) : machines.is === "only" ? machines.machines.includes(machine.id) : (pools.find(({ id }) => id === machines.name)?.machines.includes(machine.id) ?? false);
}

/** A list of machines, however it is separated. */
const numbersIn = (list: string | undefined) => [...new Set((list ?? "").split(/\D+/).filter(Boolean).map(Number))].sort((a, b) => a - b), count = (text: string | undefined) => (text === undefined || text === "" ? null : Number(text));
/** Told by what is above, or by Proxmox alone. */
const known = new Set([
  "id", "type", "digest", "next-run", "starttime", "dow", "notification-policy", "notification-target", "enabled", "comment", "schedule", "repeat-missed", "all", "exclude", "vmid", "pool", "node", "storage", "dumpdir", "prune-backups", "mode", "compress", "notes-template", "protected", "notification-mode", "mailto", "script",
  "bwlimit", "ionice", "exclude-path",
]);
/** @param options one text each, `prune-backups` being `keep-last=3,keep-daily=7` @param skippedPaths `exclude-path`, the only one that is a list */
export function jobFrom(id: string, options: Parameters, skippedPaths: string[] = [], nextRun?: number): BackupJob {
  const { mode, compress, pool, vmid, dumpdir } = options;
  return {
    id, isOn: options.enabled !== "0", comment: options.comment ?? "", node: options.node, schedule: options.schedule ?? "", catchesUp: options["repeat-missed"] === "1", nextRun, skippedPaths,
    machines: pool ? { is: "pool", name: pool } : vmid ? { is: "only", machines: numbersIn(vmid) } : { is: "all", except: numbersIn(options.exclude) },
    // Without either, Proxmox writes on `local`.
    destination: dumpdir ? { is: "folder", name: dumpdir } : { is: "storage", name: options.storage ?? "local" },
    retention: options["prune-backups"] === undefined ? undefined : readRetention(options["prune-backups"]), mode: mode === "suspend" || mode === "stop" ? mode : "snapshot",
    // `1` is what LZO was called when there was nothing else.
    compression: compress === "zstd" || compress === "gzip" || compress === "lzo" ? compress : compress === "1" ? "lzo" : "0",
    notes: readNotes(options["notes-template"] ?? ""), isProtected: options.protected === "1", notice: notices.find(notice => notice === options["notification-mode"]) ?? "auto", recipients: options.mailto ?? "", script: options.script ?? "",
    effort: { bandwidth: count(options.bwlimit), diskPriority: count(options.ionice) }, others: Object.fromEntries(Object.entries(options).filter(([name]) => !known.has(name))),
  };
}
const selected = (machines: Selection): Parameters => (machines.is === "pool" ? { pool: machines.name } : machines.is === "only" ? { vmid: machines.machines.join(",") } : { all: "1", ...(machines.except.length ? { exclude: machines.except.join(",") } : {}) });
/** All but `exclude-path`. What is left out is up to the host. */
export function jobOptions(job: BackupJob): Parameters {
  const { destination, effort, retention } = job, all: Record<string, string | number | null | undefined | false> = {
    ...job.others, schedule: job.schedule, mode: job.mode, compress: job.compression, ...selected(job.machines), node: job.node, [destination.is === "folder" ? "dumpdir" : "storage"]: destination.name, "prune-backups": retention && writeRetention(retention), "notes-template": writeNotes(job.notes),
    "notification-mode": job.notice !== "auto" && job.notice, protected: job.isProtected && "1", "repeat-missed": job.catchesUp && "1", comment: job.comment, mailto: job.recipients, script: job.script, bwlimit: effort.bandwidth, ionice: effort.diskPriority,
  };
  return { enabled: job.isOn ? "1" : "0", ...Object.fromEntries(Object.entries(all).flatMap(([name, value]) => (value === undefined || value === null || value === false || value === "" ? [] : [[name, String(value)]]))) };
}
const skipping = ({ skippedPaths }: BackupJob): Carried => (skippedPaths.length ? { "exclude-path": skippedPaths } : {});
/** What makes it out of another one. Nothing else is sent: somebody may have changed the rest in the meantime. */
export function jobChange(old: BackupJob, job: BackupJob): Carried {
  const before = jobOptions(old), after = jobOptions(job), values: Carried = Object.fromEntries(Object.entries(after).filter(([name, value]) => before[name] !== value)), gone = Object.keys(before).filter(name => !(name in after));
  // Proxmox puts the new selection beside what is left of the old one: it has to be whole.
  if (JSON.stringify(job.machines) !== JSON.stringify(old.machines)) Object.assign(values, selected(job.machines));
  // It refuses these two without the storage they are about.
  if ((values["notes-template"] !== undefined || values.protected !== undefined) && after.storage) values.storage = after.storage;
  if (job.skippedPaths.join("\n") !== old.skippedPaths.join("\n")) job.skippedPaths.length ? Object.assign(values, skipping(job)) : gone.push("exclude-path");
  return gone.length ? { ...values, delete: gone.sort().join(",") } : values;
}

/** One text for an option, whichever way Proxmox tells it: `{"keep-last":"3"}` for `keep-last=3`. */
const written = (value: unknown): string | undefined => (value === null || value === undefined ? undefined : typeof value === "boolean" ? (value ? "1" : "0") : typeof value === "object" ? Object.entries(value).map(([name, value]) => `${name}=${value}`).join(",") : String(value));
const Entries = v.array(v.looseObject({ id: text, "next-run": v.nullish(number), "exclude-path": v.nullish(v.union([v.array(text), text])) }));
/** In the order they were made. */
export const readingJobs = (link: Link): Promise<BackupJob[]> =>
  link.get(["cluster", "backup"], answer => v.parse(Entries, answer).map(({ id, "next-run": nextRun, "exclude-path": paths, ...options }) => jobFrom(id, Object.fromEntries(Object.entries(options).flatMap(([name, value]) => written(value) === undefined ? [] : [[name, written(value)!]])), [paths ?? []].flat(), nextRun ?? undefined)));
export const addJob = async (link: Link, job: BackupJob): Promise<void> => void (await link.send("POST", ["cluster", "backup"], { id: job.id, ...jobOptions(job), ...skipping(job) }));
export async function changeJob(link: Link, old: BackupJob, job: BackupJob): Promise<void> {
  const change = jobChange(old, job);
  if (Object.keys(change).length) await link.send("PUT", ["cluster", "backup", old.id], change);
}
/** The backups it has made stay. */
export const removeJob = async (link: Link, id: string): Promise<void> => void (await link.send("DELETE", ["cluster", "backup", id]));
/** Runs it now on one host, whether it is on or not, when it has something to take there. It is the same, without what says when. */
export const runJob = async (link: Link, job: BackupJob, node: string): Promise<void> => void (await link.send("POST", ["nodes", node, "vzdump"], { ...Object.fromEntries(Object.entries(jobOptions(job)).filter(([name]) => !["enabled", "schedule", "repeat-missed", "comment", "node"].includes(name))), ...skipping(job) }));
/** When a schedule comes round, as the server reckons it, from now on. Throws what is wrong with it. */
export const datesOf = (link: Link, schedule: string, count: number): Promise<number[]> => link.get(["cluster", "jobs", "schedule-analyze"], answer => v.parse(v.array(v.object({ timestamp: number })), answer).map(({ timestamp }) => timestamp), { schedule, iterations: String(count) });
