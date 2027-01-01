import * as v from "valibot";
import type { Usage } from "./cluster.ts";
import { number, share } from "./loose.ts";

export type Span = "hour" | "day" | "week" | "month" | "year";

/** One averaged moment of what Proxmox records. */
export type Sample = {
  /** In seconds. */
  at: number;
  processor: number;
  memory: Usage;
  /** Bytes per second. */
  received: number;
  sent: number;
  /** On its disks. Nothing for a host, which does not say. */
  read: number;
  written: number;
};

const Points = v.array(v.object({
  time: number, cpu: v.nullish(share), memused: v.nullish(number), memtotal: v.nullish(number), mem: v.nullish(number), maxmem: v.nullish(number),
  netin: v.nullish(number, 0), netout: v.nullish(number, 0), diskread: v.nullish(number, 0), diskwrite: v.nullish(number, 0),
}));

/** Oldest first. Moments when nothing was measured are missing: it was off, or there is nothing to average yet. */
const read = (points: unknown, memory: (point: v.InferOutput<typeof Points>[number]) => [number | null | undefined, number | null | undefined]): Sample[] =>
  v.parse(Points, points)
    .flatMap(point => {
      const { time, cpu, netin, netout, diskread, diskwrite } = point, [used, total] = memory(point);
      return cpu == null || used == null || total == null ? [] : [{ at: time, processor: cpu, memory: { used, total }, received: netin, sent: netout, read: diskread, written: diskwrite }];
    })
    .sort((a, b) => a.at - b.at);

export const readHostHistory = (points: unknown): Sample[] => read(points, ({ memused, memtotal }) => [memused, memtotal]);
export const readMachineHistory = (points: unknown): Sample[] => read(points, ({ mem, maxmem }) => [mem, maxmem]);
