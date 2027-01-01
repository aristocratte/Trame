import type { Method, Parameters } from "../../bridge.ts";
import { amount } from "../design/format.ts";
import { pathOf, taskIn, tasksOf, interrupt } from "../proxmox/calls.ts";
import type { Machine } from "../proxmox/cluster.ts";
import type { DiskFormat } from "../proxmox/configuration/disks.ts";
import { type Link, Unread } from "../servers/link.ts";
import { withDe } from "../words/french.ts";

/** `reset` and those after it are for virtual machines only. `hibernate` writes the memory to a disk and turns it off: it goes on from there at the next start. */
export type PowerAction = "start" | "shutdown" | "reboot" | "stop" | "reset" | "pause" | "resume" | "hibernate";

export type BackupOptions = { storage: string; mode: "snapshot" | "suspend" | "stop"; compression: "zstd" | "lzo" | "gzip" | "0"; notes: string; isProtected: boolean };

export type CloneOptions = {
  id: number;
  name: string;
  /** Copies the disks. Otherwise the clone of a template only keeps what differs from it. */
  isFull: boolean;
  /** For the copy. Nothing: the same as the original, like all that follows. */
  storage?: string | undefined;
  snapshot?: string | undefined;
  node?: string | undefined;
  format?: DiskFormat | undefined;
  pool?: string | undefined;
  /** In KiB a second. */
  bandwidth?: number | null;
};

/** What a machine made of a backup has that the backup does not say. What is missing is as it was. */
export type RestoreChanges = { storage?: string | undefined; name?: string | undefined; cores?: number | null; sockets?: number | null; memory?: number | null; isUnprivileged?: boolean | undefined; pool?: string | undefined; bandwidth?: number | null; startsMeanwhile?: boolean };

/** Something Proxmox does to a machine in the background. */
export type Job =
  | { is: "power"; action: PowerAction }
  /** A shutdown on other terms than the usual ones. In seconds. */
  | { is: "shutDown"; delay: number | null; cutsPower: boolean }
  | { is: "takeSnapshot"; name: string; notes: string; keepsMemory: boolean }
  /** Puts disks and settings back as they were. Everything since then is lost. */
  | { is: "restoreSnapshot"; name: string }
  | { is: "deleteSnapshot"; name: string }
  | { is: "backUp"; options: BackupOptions }
  /** Over the machine, or beside it under a number nobody has. */
  | { is: "restoreBackup"; backup: string; beside?: { id: number; keepsAddresses: boolean } | undefined; changes: RestoreChanges; volumes?: Parameters }
  | { is: "growDisk"; slot: string; size: number }
  /** To another storage, or in another format where it is. Otherwise the old volume stays, unplugged. */
  | { is: "moveDisk"; slot: string; storage: string; format?: DiskFormat | undefined; deletesOriginal: boolean }
  | { is: "giveDisk"; slot: string; machine: number; to: string }
  | { is: "clone"; options: CloneOptions }
  /** For good: a template never starts again. */
  | { is: "convertToTemplate" }
  /** A container cannot move while it runs: it is shut down, moved, and started again. `localDisks` go to the storages it names. */
  | { is: "migrate"; node: string; whileRunning: boolean; localDisks?: Record<string, string> | undefined }
  /** With its disks. `forgets` also takes it out of backup jobs, replication and high availability. */
  | { is: "delete"; forgets: boolean; destroysUnlistedDisks: boolean };

const powerTitles: Record<PowerAction, string> = {
  start: "Démarrage", shutdown: "Extinction", reboot: "Redémarrage", stop: "Arrêt forcé", reset: "Réinitialisation", pause: "Mise en pause", resume: "Reprise", hibernate: "Mise en veille prolongée",
};

export function titleOf(job: Job): string {
  switch (job.is) {
    case "power": return powerTitles[job.action];
    case "shutDown": return powerTitles.shutdown;
    case "takeSnapshot": return `Instantané ${job.name}`;
    case "restoreSnapshot": return `Retour à ${job.name}`;
    case "deleteSnapshot": return `Suppression ${withDe(job.name)}`;
    case "backUp": return `Sauvegarde sur ${job.options.storage}`;
    case "restoreBackup": return "Restauration d’une sauvegarde";
    case "growDisk": return `Agrandissement ${withDe(job.slot)} à ${amount(job.size)}`;
    case "moveDisk": return `Déplacement ${withDe(job.slot)} vers ${job.storage}${job.format ? ` en ${job.format}` : ""}`;
    case "giveDisk": return `Transfert ${withDe(job.slot)} à la machine ${job.machine}`;
    case "clone": return `Clonage vers ${job.options.name}`;
    case "convertToTemplate": return "Conversion en modèle";
    case "migrate": return `Migration vers ${job.node}`;
    case "delete": return "Suppression";
  }
}

export const isShutdown = (job: Job): boolean => job.is === "shutDown" || (job.is === "power" && job.action === "shutdown");

/** The machine nothing else can be done to meanwhile: the one it is launched on, unless a backup is restored beside it. */
export const busyMachine = (job: Job, machine: number): number => (job.is === "restoreBackup" && job.beside ? job.beside.id : machine);

/** Whether the machine is on once it has ended well. Nothing when it is as it was. */
export function leavesOn(job: Job): boolean | undefined {
  if (job.is === "shutDown") return false;
  if (job.is !== "power") return undefined;
  return ["start", "resume", "reboot", "reset"].includes(job.action) ? true : ["shutdown", "stop", "hibernate"].includes(job.action) ? false : undefined;
}

/** Only what is said is sent. */
export const filled = (parameters: Record<string, string | number | boolean | null | undefined>): Parameters =>
  Object.fromEntries(Object.entries(parameters).flatMap(([name, value]) => (value === undefined || value === null || value === "" || value === false ? [] : [[name, value === true ? "1" : String(value)]])));

type Request = { method: Method; path: string[]; parameters: Parameters };

const mebibyte = 1024 ** 2;

/** Virtual machines and containers do the same things, under names that differ. */
export function requestOf(job: Job, machine: Machine): Request {
  const isContainer = machine.kind === "container", path = pathOf(machine), noun = isContainer ? "volume" : "disk", own = ["nodes", machine.node];
  const post = (path: string[], parameters: Parameters = {}): Request => ({ method: "POST", path, parameters });
  switch (job.is) {
    case "power": {
      const { action } = job;
      // Suspending a container exists, and is something else: an experimental dump of its processes that turns it off.
      if (isContainer && ["reset", "pause", "resume", "hibernate"].includes(action)) throw new Unread({ kind: "rejected", message: "Seule une machine virtuelle sait le faire." });
      const command = action === "pause" || action === "hibernate" ? "suspend" : action;
      // Otherwise a power cut waits behind a shutdown that is still trying.
      return post([...path, "status", command], filled({ "overrule-shutdown": action === "stop", todisk: action === "hibernate" }));
    }
    case "shutDown": return post([...path, "status", "shutdown"], filled({ timeout: job.delay, forceStop: job.cutsPower }));
    case "takeSnapshot": return post([...path, "snapshot"], filled({ snapname: job.name, description: job.notes, vmstate: job.keepsMemory && !isContainer }));
    case "restoreSnapshot": return post([...path, "snapshot", job.name, "rollback"]);
    case "deleteSnapshot": return { method: "DELETE", path: [...path, "snapshot", job.name], parameters: {} };
    case "backUp": {
      const { storage, mode, compression, notes, isProtected } = job.options;
      // Unless told otherwise, Proxmox also deletes the older backups that the rules of the storage no longer want.
      return post([...own, "vzdump"], { vmid: String(machine.id), storage, mode, compress: compression, remove: "0", ...filled({ "notes-template": templateFor(notes), protected: isProtected }) });
    }
    case "restoreBackup": {
      const { beside, changes, volumes = {} } = job;
      return post([...own, isContainer ? "lxc" : "qemu"], {
        ...volumes,
        [isContainer ? "ostemplate" : "archive"]: job.backup,
        ...filled({
          vmid: busyMachine(job, machine.id), restore: isContainer,
          // Without `force`, Proxmox refuses a number that is taken.
          force: !beside, unique: beside && !beside.keepsAddresses,
          storage: changes.storage, [isContainer ? "hostname" : "name"]: changes.name, cores: changes.cores, memory: changes.memory && Math.floor(changes.memory / mebibyte), pool: changes.pool, bwlimit: changes.bandwidth,
          ...(isContainer ? {} : { sockets: changes.sockets, "live-restore": changes.startsMeanwhile }),
        }),
        ...(isContainer && changes.isUnprivileged !== undefined ? { unprivileged: changes.isUnprivileged ? "1" : "0" } : {}),
      });
    }
    case "growDisk": return { method: "PUT", path: [...path, "resize"], parameters: { disk: job.slot, size: String(job.size) } };
    case "moveDisk": return post([...path, `move_${noun}`], { [noun]: job.slot, ...filled({ storage: job.storage, delete: job.deletesOriginal, format: isContainer ? undefined : job.format }) });
    case "giveDisk": return post([...path, `move_${noun}`], { [noun]: job.slot, "target-vmid": String(job.machine), [`target-${noun}`]: job.to });
    case "clone": {
      const { id, name, isFull, storage, snapshot, node, format, pool, bandwidth } = job.options;
      return post([...path, "clone"], {
        newid: String(id), full: isFull ? "1" : "0",
        // A linked clone stays on the storage of its template, and the volumes of a container are not files.
        ...filled({ [isContainer ? "hostname" : "name"]: name, storage: isFull && storage, snapname: snapshot, target: node, format: isFull && !isContainer && format, pool, bwlimit: isFull && bandwidth }),
      });
    }
    case "convertToTemplate": return post([...path, "template"]);
    case "migrate": {
      // `local-lvm:data`. One that is not named keeps its name.
      const moves = Object.entries(job.localDisks ?? {}).filter(([from, to]) => from !== to).map(([from, to]) => `${from}:${to}`).sort().join(",");
      return post([...path, "migrate"], filled({ target: job.node, [isContainer ? "restart" : "online"]: job.whileRunning, "with-local-disks": !!job.localDisks && !isContainer, [isContainer ? "target-storage" : "targetstorage"]: moves }));
    }
    // Both are spelled out: what Proxmox destroys unless told otherwise has changed from one version to the next.
    case "delete": return { method: "DELETE", path, parameters: { purge: job.forgets ? "1" : "0", "destroy-unreferenced-disks": job.destroysUnlistedDisks ? "1" : "0" } };
  }
}

/** Proxmox takes notes as a template: a single line, where `\n` starts another and `{{vmid}}` is replaced. */
export const templateFor = (notes: string): string =>
  notes.replaceAll("\\", "\\\\").split(/\r?\n/).join("\\n")
    // Nothing escapes braces: an invisible character between the first two keeps them from being read.
    .replace(/\{\{(?=[^\s{}]+\}\})/g, "{\u2060{");

/** Returns the task that does it, once it has started. */
export async function launch(link: Link, job: Job, machine: Machine): Promise<string> {
  const { method, path, parameters } = requestOf(job, machine), begin = async (parameters: Parameters) => taskIn(await link.send(method, path, parameters));
  if (job.is === "convertToTemplate" && machine.kind === "container") {
    // Proxmox starts a task there too, and does not say which.
    await link.send(method, path, parameters);
    const task = (await tasksOf(link, machine)).find(({ kind }) => kind === "vztemplate");
    if (!task) throw new Unread({ kind: "rejected", message: "Proxmox n’a lancé aucune tâche." });
    return task.id;
  }
  try {
    return await begin(parameters);
  } catch (error) {
    // Refused for a machine under high availability, which has its own way to stop it, and unknown before version 8.2.
    if (!("overrule-shutdown" in parameters) || !(error instanceof Unread) || !error.message.includes("overrule-shutdown")) throw error;
    // Until it ends, a shutdown keeps everything else waiting. If it cannot be ended, the power cut will say so.
    if (error.message.includes("not defined")) for (const task of await tasksOf(link, machine)) if (!task.outcome && task.kind.endsWith("shutdown")) await interrupt(link, task.id).catch(() => undefined);
    return begin({});
  }
}
