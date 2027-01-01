import type { PowerAction } from "../machines/jobs.ts";
import { loadOf, type Machine, type Storage } from "../proxmox/cluster.ts";

/** `accueil-web, vitrine-web et home-lab` */
export const sentence = (machines: Machine[]): string => new Intl.ListFormat("fr", { type: "conjunction" }).format(machines.map(({ name }) => name));
/** Those of several machines a command makes sense for: nobody has to sort them out first. @param isBusy in the middle of something already */
export const targetsOf = (action: Extract<PowerAction, "start" | "reboot" | "shutdown"> | "backUp", machines: Machine[], isBusy: (machine: number) => boolean): Machine[] =>
  machines.filter(machine => !isBusy(machine.id) && (action === "backUp" || (machine.state.is !== "template" && !loadOf(machine) === (action === "start"))));
/** Those that every one of them can reach. */
export const commonStorages = (each: Storage[][]): Storage[] => (each[0] ?? []).filter(({ name }) => each.every(storages => storages.some(storage => storage.name === name)));
