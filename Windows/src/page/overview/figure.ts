import { amount, percent, perSecond } from "../design/format.ts";
import { type Cluster, type Node, share, type Storage } from "../proxmox/cluster.ts";
import type { Sample } from "../proxmox/history.ts";
import { measures, type Metric } from "../history/metric.ts";

/** What a tile says of one measure, now: `8,3 Go`, `sur 10 Go`. */
export type Figure = {
  value: string;
  note: string;
  /** Missing when the value is not a share of anything known. */
  share?: number;
  /** What the share is of, when the note does not say it. */
  reference?: string;
};

const unmeasured: Figure = { value: "–", note: "aucune mesure récente" };

/** Proxmox averages speeds every minute. They have no limit of their own: they are compared to the fastest minute of the last hour. */
export function speedOf(metric: "network" | "disk", lastHour: Sample[], now: number): Figure {
  const [line, other = line] = measures[metric].lines, latest = lastHour.at(-1), peak = Math.max(0, ...lastHour.map(line.value));
  if (!latest || now - latest.at >= 300) return unmeasured;
  return {
    value: perSecond(line.value(latest)), note: `${line.participle}, ${perSecond(other.value(latest))} ${other.participle}`,
    share: peak ? line.value(latest) / peak : 0, reference: `Comparé au pic de la dernière heure\u00A0: ${perSecond(peak)}`,
  };
}

export const roomsOf = ({ storages }: Cluster, node: Node): Storage[] => storages.filter(storage => storage.isShared || storage.node === node.id);

export function figure(metric: Metric, node: Node, cluster: Cluster, lastHour: Sample[], now: number): Figure {
  const { load } = node;
  if (!load) return { value: "–", note: "le serveur ne répond pas" };
  switch (metric) {
    case "processor": return { value: percent(load.processor), note: `sur ${load.cores} threads`, share: load.processor };
    case "memory": return { value: amount(load.memory.used), note: `sur ${amount(load.memory.total)}`, share: share(load.memory) };
    case "network": return speedOf("network", lastHour, now);
    case "disk": {
      const usages = roomsOf(cluster, node).flatMap(({ usage }) => usage ?? []);
      const usage = { used: usages.reduce((sum, { used }) => sum + used, 0), total: usages.reduce((sum, { total }) => sum + total, 0) };
      return usage.total ? { value: amount(usage.used), note: `sur ${amount(usage.total)}`, share: share(usage) } : unmeasured;
    }
  }
}
