import type { Snapshot } from "../../proxmox/snapshots.ts";

/** @property isPast it leads to the machine as it is now */
export type Line = { lane: number; isPast: boolean };

export type Step = {
  snapshot: Snapshot;
  lane: number;
  /** The lines of what was taken from this one, its own lane first. */
  arriving: Line[];
  /** The line to where it comes from itself. */
  leaving: Line | undefined;
  /** The lines that only go by. */
  passing: Line[];
};

/** From the present down to the oldest. @property present the line that leaves the present, when the machine comes from one of them */
export type Lineage = { steps: Step[]; laneCount: number; present: Line | undefined };

/**
 * Where the snapshots of a machine come from, and the lines that show it.
 * Going back to a snapshot and taking another one from there opens a branch. What led to the present stays in the first lane.
 * @param origin the snapshot the machine comes from, as it is now
 */
export function lineageOf(snapshots: Snapshot[], origin: string | undefined): Lineage {
  const known = new Map(snapshots.map(snapshot => [snapshot.name, snapshot])), past = new Set<string>();
  for (let ancestor = known.get(origin ?? ""); ancestor && !past.has(ancestor.name); ancestor = known.get(ancestor.parent ?? "")) past.add(ancestor.name);

  // What each lane is on its way to.
  const lanes: (string | undefined)[] = [known.get(origin ?? "")?.name];
  const line = (lane: number): Line[] => (lanes[lane] === undefined ? [] : [{ lane, isPast: lane === 0 && past.has(lanes[lane]) }]);
  const [present] = line(0), steps: Step[] = [];

  const takenAt = ({ takenAt }: Snapshot) => takenAt ?? Number.POSITIVE_INFINITY;
  let remaining = snapshots.toSorted((a, b) => takenAt(b) - takenAt(a) || (a.name < b.name ? 1 : -1));
  while (remaining.length) {
    // Nothing comes before what was taken from it, even when the clock of the host has gone back.
    // Snapshots that come from each other can only be a file edited by hand: any order will do.
    const expected = new Set(remaining.flatMap(({ name, parent }) => (parent === undefined || parent === name ? [] : [parent])));
    const snapshot = remaining.find(({ name }) => !expected.has(name)) ?? remaining[0]!;
    remaining = remaining.filter(other => other !== snapshot);

    const ending = lanes.flatMap((name, lane) => (name === snapshot.name ? [lane] : [])), free = lanes.indexOf(undefined), lane = ending[0] ?? (free < 0 ? lanes.length : free);
    const arriving = ending.flatMap(line);
    for (const lane of ending) lanes[lane] = undefined;
    const passing = lanes.flatMap((_, lane) => line(lane));
    lanes[lane] = remaining.find(({ name }) => name === snapshot.parent)?.name;
    steps.push({ snapshot, lane, arriving, leaving: line(lane)[0], passing });
  }
  return { steps, laneCount: lanes.length, present };
}
