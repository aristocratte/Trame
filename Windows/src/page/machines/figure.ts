import { amount, number, percent, perSecond } from "../design/format.ts";
import type { Metric } from "../history/metric.ts";
import { type Figure, speedOf } from "../overview/figure.ts";
import { type Machine, share } from "../proxmox/cluster.ts";
import type { Sample } from "../proxmox/history.ts";

/** What a tile says of one measure of a machine, now. */
export function machineFigure(metric: Metric, { state, limits, lock }: Machine, lastHour: Sample[], now: number): Figure {
  if (state.is === "unknown") return { value: "–", note: "pas de nouvelles du serveur" };
  const of = (used: number, total: number): Figure => ({ value: amount(used), note: `sur ${amount(total)}`, share: share({ used, total }) });
  const cores = `sur ${number(limits.cores)}\u00A0${limits.cores < 2 ? "cœur" : "cœurs"}`;
  if (!("load" in state)) {
    // Full or not, a disk stays when the machine is off.
    if (metric === "disk") return { value: amount(limits.disk), note: "au total" };
    if (metric === "memory") return of(0, limits.memory);
    if (metric === "processor") return { value: percent(0), note: cores, share: 0 };
    return { value: perSecond(0), note: state.is === "template" ? "ne s’allume jamais" : lock === "suspended" ? "machine en veille" : "machine éteinte", share: 0 };
  }
  const { load } = state;
  // Nobody has measured it yet: a machine that is on never holds nothing.
  if (load.memory === 0) return metric === "disk" ? { value: amount(limits.disk), note: "au total" } : metric === "network" ? { value: "–", note: "pas encore mesuré" } : { value: "–", note: metric === "processor" ? cores : `sur ${amount(limits.memory)}`, share: 0 };
  switch (metric) {
    case "processor": return { value: percent(load.processor), note: cores, share: load.processor };
    case "memory": return of(load.memory, limits.memory);
    // Only a container tells how full it is: a virtual machine shows how fast it goes, as the network does.
    case "disk": if (load.disk !== undefined) return of(load.disk, limits.disk);
  }
  return state.is === "paused" ? { value: perSecond(0), note: "machine en pause", share: 0 } : speedOf(metric, lastHour, now);
}

/** Why nothing was measured over a whole period. */
export const silenceOf = ({ state }: Machine): string => ("load" in state ? "Aucune mesure pour l’instant" : state.is === "template" ? "Un modèle ne s’allume jamais" : "Éteinte pendant toute la période");
