import { Play, Power, RotateCw, Square, type LucideIcon } from "lucide-react";
import { loadOf, type Machine, type Node } from "../proxmox/cluster.ts";
import { restartHost, shutDownHost, shutDownMachines, startMachines } from "../proxmox/power.ts";
import type { Link } from "../servers/link.ts";

/** What can be done to a host as a whole, or to all its machines together. */
export const hostCommands = { startMachines: { title: "Démarrer toutes les machines", icon: Play }, shutDownMachines: { title: "Éteindre toutes les machines", icon: Square }, restart: { title: "Redémarrer le serveur", icon: RotateCw }, shutDown: { title: "Éteindre le serveur", icon: Power } } as const satisfies Record<string, { title: string; icon: LucideIcon }>;
export type HostCommand = keyof typeof hostCommands;

/** Those of a host that a command can be about. */
export const machinesOn = (machines: Machine[], node: string): Machine[] => machines.filter(machine => machine.node === node && machine.state.is !== "template");
/** The machines it changes. */
const concerned = (command: HostCommand, machines: Machine[]) => machines.filter(machine => !loadOf(machine) === (command === "startMachines"));
/** Why it makes no sense now, nothing when it does. */
export function commandObstacle(command: HostCommand, node: Node, machines: Machine[]): string | undefined {
  if (!node.load) return "Le serveur ne répond pas";
  return command === "startMachines" || command === "shutDownMachines" ? (concerned(command, machines).length ? undefined : command === "startMachines" ? "Elles sont toutes allumées" : "Aucune n’est allumée") : undefined;
}
export function commandQuestion(command: HostCommand, node: string, machines: Machine[]): { text: string; consequence: string } {
  const names = concerned(command, machines).map(({ name }) => name).join(", "), first = names ? `${names}\u00A0: ces machines s’éteignent d’abord. ` : "";
  return {
    startMachines: { text: "Démarrer toutes les machines\u00A0?", consequence: names }, shutDownMachines: { text: "Éteindre toutes les machines\u00A0?", consequence: `${names}. Au bout de trois minutes, celles qui ne répondent pas sont arrêtées de force.` },
    restart: { text: `Redémarrer ${node}\u00A0?`, consequence: `${first}Le serveur ne répondra plus pendant quelques minutes. Seules les machines réglées sur « Démarrer avec le serveur » reviendront d’elles-mêmes.` },
    shutDown: { text: `Éteindre ${node}\u00A0?`, consequence: `${first}Personne ne pourra le rallumer à distance\u00A0: il faudra appuyer sur son bouton.` },
  }[command];
}
export async function perform(command: HostCommand, link: Link, node: string, machines: Machine[]): Promise<void> {
  const ids = concerned(command, machines).map(({ id }) => id);
  switch (command) {
    case "startMachines": return void (await startMachines(link, node, ids));
    case "shutDownMachines": return void (await shutDownMachines(link, node, ids));
    case "restart": return restartHost(link, node);
    case "shutDown": return shutDownHost(link, node);
  }
}
