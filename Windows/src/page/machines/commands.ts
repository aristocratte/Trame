import { Activity, Archive, ArrowLeftRight, Camera, CopyPlus, Layers, type LucideIcon, Moon, Pause, Play, Power, RotateCcw, RotateCw, Trash2, ZapOff } from "lucide-react";
import { loadOf, type Machine } from "../proxmox/cluster.ts";
import type { Configuration } from "../proxmox/configuration/configuration.ts";
import { settings } from "../proxmox/configuration/settings.ts";
import { Store } from "../store.ts";
import { isShutdown, type Job, type PowerAction } from "./jobs.ts";

/** What can be asked of a machine as a whole. */
export type Command = "start" | "resume" | "reboot" | "shutdown" | "stop" | "reset" | "pause" | "hibernate" | "takeSnapshot" | "backUp" | "clone" | "convertToTemplate" | "migrate" | "openMonitor" | "delete";

type Identity = { title: string; icon: LucideIcon; /** What Proxmox calls it, and what people do. */ otherNames: string[]; shortcut?: string };

export const commandWords: Record<Command, Identity> = {
  start: { title: "Démarrer", icon: Play, otherNames: ["start", "allumer", "lancer"], shortcut: "Ctrl R" },
  resume: { title: "Reprendre", icon: Play, otherNames: ["resume", "réveiller", "continuer"], shortcut: "Ctrl R" },
  reboot: { title: "Redémarrer", icon: RotateCw, otherNames: ["reboot", "restart", "redémarrage", "relancer"], shortcut: "Ctrl R" },
  shutdown: { title: "Éteindre", icon: Power, otherNames: ["shutdown", "arrêt", "arrêter", "stopper", "extinction"] },
  stop: { title: "Forcer l’arrêt", icon: ZapOff, otherNames: ["stop", "couper le courant", "tuer", "kill"] },
  reset: { title: "Réinitialiser", icon: RotateCcw, otherNames: ["reset", "forcer le redémarrage"] },
  pause: { title: "Mettre en pause", icon: Pause, otherNames: ["suspend", "pause", "figer", "geler"] },
  hibernate: { title: "Mettre en veille prolongée", icon: Moon, otherNames: ["hibernate", "veille", "endormir", "hiberner"] },
  takeSnapshot: { title: "Prendre un instantané", icon: Camera, otherNames: ["snapshot", "instantané"] },
  backUp: { title: "Sauvegarder", icon: Archive, otherNames: ["vzdump", "backup", "faire une sauvegarde"] },
  clone: { title: "Cloner", icon: CopyPlus, otherNames: ["clone", "clonage", "dupliquer", "copier"], shortcut: "Ctrl D" },
  convertToTemplate: { title: "Convertir en modèle", icon: Layers, otherNames: ["template", "modèle"] },
  migrate: { title: "Migrer", icon: ArrowLeftRight, otherNames: ["migrate", "migration", "déplacer vers un autre serveur"] },
  openMonitor: { title: "Moniteur QEMU", icon: Activity, otherNames: ["monitor", "hmp", "commandes qemu", "déboguer"] },
  delete: { title: "Supprimer", icon: Trash2, otherNames: ["destroy", "suppression", "effacer", "détruire"] },
};

/** How a command goes through: at once, once a question is answered, or after a window that asks for the rest. */
export type Course = { job: Job; question?: { text: string; consequence?: string } } | { form: "takeSnapshot" | "backUp" | "clone" | "migrate" | "delete" | "openMonitor" };

/** One click never stops a machine, and what is lost is said before it is. */
export function courseOf(command: Command, { name }: Machine): Course {
  const power = (action: PowerAction): Job => ({ is: "power", action });
  switch (command) {
    case "start": case "resume": case "pause": case "hibernate": return { job: power(command) };
    case "reboot": return { job: power("reboot"), question: { text: `Redémarrer ${name}\u00A0?` } };
    case "shutdown": return { job: power("shutdown"), question: { text: `Éteindre ${name}\u00A0?` } };
    case "stop": return { job: power("stop"), question: { text: `Forcer ${name} à s’arrêter\u00A0?`, consequence: "Comme si on coupait le courant\u00A0: ce qui n’est pas encore écrit sur ses disques est perdu." } };
    case "reset": return { job: power("reset"), question: { text: `Réinitialiser ${name}\u00A0?`, consequence: "Elle repart sans s’être éteinte\u00A0: ce qui n’est pas encore écrit sur ses disques est perdu." } };
    case "convertToTemplate": return { job: { is: "convertToTemplate" }, question: { text: `Convertir ${name} en modèle\u00A0?`, consequence: "C’est définitif\u00A0: un modèle ne démarre plus, il sert à créer des clones." } };
    default: return { form: command };
  }
}

/** Asked for from elsewhere than the page of the machine: its header carries it out. */
export const commandAsked = new Store<Command | undefined>(undefined);

/** A machine as its commands see it. @property job what it was asked from here and has not finished */
export type Situation = { machine: Machine; job: Job | undefined; hasOtherNode: boolean };

const everyday: Command[] = ["start", "resume", "reboot", "shutdown"];
const families: Command[][] = [["stop", "reset", "pause", "hibernate"], ["takeSnapshot", "backUp"], ["clone", "convertToTemplate", "migrate"], ["openMonitor"], ["delete"]];

/** What is asked every day. */
export const mainCommands = (situation: Situation): Command[] => (situation.machine.state.is === "template" ? ["clone"] : everyday.filter(command => !misfit(command, situation)));
/** Everything else, by family. What makes no sense for this machine is left out. */
export const otherCommands = (situation: Situation): Command[][] => families.map(family => family.filter(command => !misfit(command, situation) && !mainCommands(situation).includes(command))).filter(family => family.length);

/** Why a command cannot go through now, in a few words. */
export const refusalOf = (command: Command, situation: Situation): string | undefined => misfit(command, situation) ?? (isFree(command, situation) ? undefined : "Elle est occupée");

/** Its memory waits on a disk for the next start. Proxmox calls that a lock. */
const isHibernated = ({ state, lock }: Machine): boolean => state.is === "stopped" && lock === "suspended";

/** A machine does one thing at a time. Only cutting the power interrupts it, when it is shutting down: Proxmox allows it then, not during a reboot. */
function isFree(command: Command, { machine, job }: Situation): boolean {
  if (command === "stop" && job && isShutdown(job)) return true;
  if (command === "resume" || command === "delete") return !job && (!machine.lock || isHibernated(machine));
  return !job && !machine.lock;
}

/** What has nothing to do with the moment: the machine is not of the right kind, or not in the right state. */
function misfit(command: Command, { machine, hasOtherNode }: Situation): string | undefined {
  const { state, kind, lock } = machine, isContainer = kind === "container", isTemplate = state.is === "template";
  // Proxmox says nothing either of a machine it is making: that one is held.
  if (state.is === "unknown" && !lock) return "Pas de nouvelles de son serveur";
  switch (command) {
    case "convertToTemplate": return isTemplate ? "C’est déjà un modèle" : undefined;
    case "takeSnapshot": return isTemplate ? "Un modèle ne change pas" : undefined;
    case "migrate": return hasOtherNode ? undefined : "Il faut un deuxième serveur";
    case "openMonitor": return isContainer ? "Pour les machines virtuelles" : loadOf(machine) ? undefined : "Elle est éteinte";
    case "backUp": case "clone": case "delete": return undefined;
  }
  if (isContainer && ["reset", "pause", "resume", "hibernate"].includes(command)) return "Pour les machines virtuelles";
  switch (state.is) {
    case "template": return "Un modèle ne démarre pas";
    case "running": return command === "start" ? "Elle est déjà allumée" : command === "resume" ? "Elle n’est pas en pause" : undefined;
    // Its system cannot hear anything.
    case "paused": return command === "resume" || command === "stop" ? undefined : "Elle est en pause";
    case "stopped": return isHibernated(machine) ? (command === "resume" ? undefined : "Elle est en veille") : command === "start" ? undefined : "Elle est éteinte";
    case "unknown": return undefined;
  }
}

/** What has to be settled before Proxmox accepts a command. */
export type Obstacle = { is: "on" } | { is: "protected" } | { is: "snapshots"; count: number } | { is: "needsSnapshot" };

/** @param snapshots how many it has, nothing as long as nobody knows */
export function obstaclesTo(command: Command, machine: Machine, configuration: Configuration, snapshots: number | undefined): Obstacle[] {
  const isOn = loadOf(machine) !== undefined, found: Obstacle[] = [];
  if (command === "delete" && configuration.get(settings.isProtected)) found.push({ is: "protected" });
  if ((command === "delete" || command === "convertToTemplate") && isOn) found.push({ is: "on" });
  // A template cannot have any.
  if (command === "convertToTemplate" && snapshots) found.push({ is: "snapshots", count: snapshots });
  // A container that runs is only copied from one.
  if (command === "clone" && machine.kind === "container" && isOn && snapshots === 0) found.push({ is: "needsSnapshot" });
  return found;
}
