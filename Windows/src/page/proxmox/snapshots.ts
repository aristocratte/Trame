import * as v from "valibot";
import { flag, number, text } from "./loose.ts";

/** A machine's disks and settings at one moment. */
export type Snapshot = {
  name: string;
  notes: string;
  /** In seconds. */
  takenAt: number | undefined;
  /** The one it was taken after. */
  parent: string | undefined;
  /** What was running is in it. */
  hasMemory: boolean;
};

const Entries = v.array(v.object({ name: text, description: v.nullish(text, ""), snaptime: v.nullish(number), parent: v.nullish(text), vmstate: v.nullish(flag, false) }));

/** Oldest first, without the one Proxmox adds for the present. */
export const readSnapshots = (entries: unknown): Snapshot[] =>
  v.parse(Entries, entries)
    .filter(({ name }) => name !== "current")
    .map(({ name, description, snaptime, parent, vmstate }) => ({ name, notes: description.trim(), takenAt: snaptime ?? undefined, parent: parent ?? undefined, hasMemory: vmstate }))
    .sort((a, b) => (a.takenAt ?? 0) - (b.takenAt ?? 0));

/** The snapshot the machine has gone on from since. */
export const currentParent = (entries: unknown): string | undefined => v.parse(Entries, entries).find(({ name }) => name === "current")?.parent ?? undefined;
