import { Archive, ArchiveRestore, ArrowLeftRight, BadgeCheck, Box, Camera, CircleArrowDown, CopyPlus, Expand, HardDrive, Layers, type LucideIcon, Moon, Network, Pause, Play, Plus, Power, RefreshCw, RotateCcw, RotateCw, Settings, SlidersHorizontal, Square, SquareTerminal, StepForward, Trash2, Undo2, Upload, Users } from "lucide-react";
import type { Task } from "../proxmox/tasks.ts";

export type TaskFamily = "power" | "backups" | "snapshots" | "machines" | "files" | "consoles" | "host";
export type TaskWords = { title: string; family: TaskFamily };

/** Containers say `vz` where virtual machines say `qm`. */
const ofMachines: Record<string, TaskWords> = {
  start: { title: "Démarrage", family: "power" },
  stop: { title: "Arrêt forcé", family: "power" },
  shutdown: { title: "Extinction", family: "power" },
  reboot: { title: "Redémarrage", family: "power" },
  reset: { title: "Réinitialisation", family: "power" },
  suspend: { title: "Mise en pause", family: "power" },
  pause: { title: "Mise en pause", family: "power" },
  resume: { title: "Reprise", family: "power" },
  create: { title: "Création", family: "machines" },
  destroy: { title: "Suppression", family: "machines" },
  clone: { title: "Clonage", family: "machines" },
  template: { title: "Conversion en modèle", family: "machines" },
  migrate: { title: "Migration", family: "machines" },
  config: { title: "Configuration", family: "machines" },
  restore: { title: "Restauration", family: "backups" },
  snapshot: { title: "Instantané", family: "snapshots" },
  rollback: { title: "Restauration d’un instantané", family: "snapshots" },
  delsnapshot: { title: "Suppression d’un instantané", family: "snapshots" },
  move: { title: "Déplacement d’un disque", family: "files" },
  mount: { title: "Montage des disques", family: "files" },
  umount: { title: "Démontage des disques", family: "files" },
};

const others: Record<string, TaskWords> = {
  qmigrate: { title: "Migration", family: "machines" },
  startall: { title: "Démarrage des machines", family: "power" },
  stopall: { title: "Extinction des machines", family: "power" },
  suspendall: { title: "Mise en veille des machines", family: "power" },
  migrateall: { title: "Migration des machines", family: "machines" },
  vzdump: { title: "Sauvegarde", family: "backups" },
  "pbs-download": { title: "Extraction depuis une sauvegarde", family: "backups" },
  resize: { title: "Agrandissement d’un disque", family: "files" },
  move_volume: { title: "Déplacement d’un disque", family: "files" },
  imgdel: { title: "Suppression d’un fichier", family: "files" },
  unknownimgdel: { title: "Suppression d’un disque orphelin", family: "files" },
  imgcopy: { title: "Envoi d’un fichier", family: "files" },
  download: { title: "Téléchargement", family: "files" },
  push_file: { title: "Envoi d’un fichier", family: "files" },
  pull_file: { title: "Récupération d’un fichier", family: "files" },
  vncproxy: { title: "Console", family: "consoles" },
  termproxy: { title: "Console", family: "consoles" },
  spiceproxy: { title: "Console", family: "consoles" },
  vncshell: { title: "Console du serveur", family: "consoles" },
  spiceshell: { title: "Console du serveur", family: "consoles" },
  aptupdate: { title: "Recherche de mises à jour", family: "host" },
  srvstart: { title: "Démarrage d’un service", family: "host" },
  srvstop: { title: "Arrêt d’un service", family: "host" },
  srvrestart: { title: "Redémarrage d’un service", family: "host" },
  srvreload: { title: "Rechargement d’un service", family: "host" },
  reloadnetworkall: { title: "Rechargement du réseau", family: "host" },
  hastart: { title: "Démarrage par la haute disponibilité", family: "power" },
  hastop: { title: "Arrêt par la haute disponibilité", family: "power" },
  hashutdown: { title: "Extinction par la haute disponibilité", family: "power" },
  hamigrate: { title: "Migration par la haute disponibilité", family: "machines" },
  clustercreate: { title: "Création du cluster", family: "host" },
  clusterjoin: { title: "Entrée dans un cluster", family: "host" },
  "auth-realm-sync": { title: "Synchronisation des comptes", family: "host" },
  "auth-realm-sync-test": { title: "Essai de synchronisation des comptes", family: "host" },
  acmeregister: { title: "Inscription ACME", family: "host" },
  acmeupdate: { title: "Modification du compte ACME", family: "host" },
  acmerefresh: { title: "Actualisation du compte ACME", family: "host" },
  acmedeactivate: { title: "Désactivation du compte ACME", family: "host" },
  acmenewcert: { title: "Commande d’un certificat", family: "host" },
  acmerenew: { title: "Renouvellement du certificat", family: "host" },
  acmerevoke: { title: "Révocation du certificat", family: "host" },
  diskinit: { title: "Initialisation d’un disque", family: "host" },
  wipedisk: { title: "Effacement d’un disque", family: "host" },
  dircreate: { title: "Création d’un dossier de stockage", family: "host" },
  dirremove: { title: "Suppression d’un dossier de stockage", family: "host" },
  lvmcreate: { title: "Création d’un stockage LVM", family: "host" },
  lvmremove: { title: "Suppression d’un stockage LVM", family: "host" },
  lvmthincreate: { title: "Création d’un stockage LVM-Thin", family: "host" },
  lvmthinremove: { title: "Suppression d’un stockage LVM-Thin", family: "host" },
  zfscreate: { title: "Création d’un stockage ZFS", family: "host" },
  zfsremove: { title: "Suppression d’un stockage ZFS", family: "host" },
  cephsetpool: { title: "Modification d’un pool Ceph", family: "host" },
  cephsetflags: { title: "Réglages de Ceph", family: "host" },
  cephfscreate: { title: "Création de CephFS", family: "host" },
  cephdestroyfs: { title: "Suppression de CephFS", family: "host" },
};

/** For a virtual machine, this one writes the memory to a disk. Freezing it is `qmpause`. */
const hibernation: TaskWords = { title: "Mise en veille prolongée", family: "power" };

const parts: Record<string, string> = { mds: "d’un MDS", mgr: "d’un gestionnaire", mon: "d’un moniteur", osd: "d’un OSD", pool: "d’un pool" };

/** How a kind of task is called: its own name when nobody knows it. */
export function taskWords(kind: string): TaskWords {
  if (kind === "qmsuspend") return hibernation;
  const [, system, work = ""] = kind.match(/^(vz|qm)(.+)$/) ?? [];
  const known = others[kind] ?? (system ? ofMachines[work] : undefined);
  if (known) return known;
  const [, change, part = ""] = kind.match(/^ceph(create|destroy)(.+)$/) ?? [];
  return change && parts[part] ? { title: `${change === "create" ? "Création" : "Suppression"} ${parts[part]} Ceph`, family: "host" } : { title: kind, family: "host" };
}

/** What to say when it did not go well. A console is always left before its end. */
export function failureOfTask({ kind, outcome }: Task): string | undefined {
  if (!outcome || outcome.is === "succeeded" || (outcome.is === "cutShort" && taskWords(kind).family === "consoles")) return undefined;
  return outcome.is === "failed" ? outcome.reason : "Interrompue avant la fin";
}

export const familyTitles: Record<TaskFamily, string> = {
  power: "Marche et arrêt", backups: "Sauvegardes", snapshots: "Instantanés", machines: "Machines", files: "Disques et fichiers", consoles: "Consoles", host: "Serveur",
};

const ofFamilies: Record<TaskFamily, LucideIcon> = { power: Power, backups: Archive, snapshots: Camera, machines: Box, files: HardDrive, consoles: SquareTerminal, host: Settings };

/** The first that the kind of a task matches. Otherwise it is drawn like its family. */
const drawn: [RegExp, LucideIcon][] = [
  [/^(vz|qm)?start(all)?$|^hastart$/, Play], [/^(vz|qm)stop$|^hastop$/, Square], [/reboot$/, RotateCw], [/reset$/, RotateCcw], [/^qmsuspend$|^suspendall$/, Moon], [/(suspend|pause)$/, Pause], [/resume$/, StepForward],
  [/rollback$/, Undo2], [/^(vz|qm)create$/, Plus], [/(destroy|delsnapshot|imgdel|wipedisk|remove)$/, Trash2], [/clone$/, CopyPlus], [/template$/, Layers], [/migrate(all)?$/, ArrowLeftRight], [/config$/, SlidersHorizontal],
  [/restore$|^pbs-download$/, ArchiveRestore], [/^resize$/, Expand], [/^(imgcopy|push_file)$/, Upload], [/^(download|pull_file)$/, CircleArrowDown], [/^aptupdate$/, RefreshCw], [/^reloadnetwork/, Network], [/^auth-realm/, Users], [/^acme/, BadgeCheck],
  [/^(disk|dir|lvm|zfs|ceph)/, HardDrive],
];
export const taskIcon = (kind: string): LucideIcon => drawn.find(([pattern]) => pattern.test(kind))?.[1] ?? ofFamilies[taskWords(kind).family];
