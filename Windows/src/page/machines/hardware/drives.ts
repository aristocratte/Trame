import { amount } from "../../design/format.ts";
import type { Cluster, Machine, Storage } from "../../proxmox/cluster.ts";
import { diskStorages } from "../../proxmox/cluster.ts";
import type { Configuration } from "../../proxmox/configuration/configuration.ts";
import { type Bus, buses, type Disk, diskIn, disksOf, formatOf, isBus, isCloudInit, isPlanned, storageOf } from "../../proxmox/configuration/disks.ts";
import { familyOf } from "../../proxmox/configuration/layout.ts";
import { bootDevices, disk, diskLimits, firmware, settings } from "../../proxmox/configuration/settings.ts";
import { fileName } from "../../proxmox/volumes.ts";
import type { Part } from "./part.ts";

const gibibyte = 1024 ** 3;

/** A disk that Proxmox is asked to make: `local-lvm:32` is 32 GiB on `local-lvm`. Nothing for a volume that exists. */
export function requestIn(volume: string): { storage: string; size: number } | undefined {
  const [, storage, size] = volume.match(/^([^:/]+):(\d+)$/) ?? [];
  return storage && size ? { storage, size: Number(size) } : undefined;
}

export const busTitles: Record<Bus, string> = { scsi: "SCSI", virtio: "VirtIO", sata: "SATA", ide: "IDE" };
export const allBuses = ["scsi", "virtio", "sata", "ide"] as const;
export const busesForDiscs: readonly Bus[] = ["ide", "sata", "scsi"];
export const busOf = (slot: string): Bus | undefined => {
  const family = familyOf(slot);
  return isBus(family) ? family : undefined;
};
/** SCSI disks share the thread of their controller, unless each has its own controller. */
export const canHaveOwnThread = (bus: Bus | undefined, controller: string): boolean => bus === "virtio" || (bus === "scsi" && controller === "virtio-scsi-single");

/** Takes a disk to another slot, without what the new bus cannot do: Proxmox would refuse it all. */
export function movedInto(part: Part, slot: string): Part {
  const moved = part.movedTo(slot), bus = busOf(slot);
  const withoutSSD = bus === "virtio" ? moved.with(disk.looksLikeSSD, false).with(disk.worldWideName, "") : moved;
  const withoutThread = bus === "scsi" || bus === "virtio" ? withoutSSD : withoutSSD.with(disk.isReadOnly, false).with(disk.hasOwnThread, false);
  return bus === "scsi" ? withoutThread : withoutThread.with(disk.vendor, "").with(disk.product, "");
}

/** @param taken with what is on its way out, whose slot is not free yet */
export const freeOn = (bus: Bus, taken: Configuration): string[] => Array.from({ length: buses[bus] }, (_, rank) => `${bus}${rank}`).filter(slot => taken.options[slot] === undefined);

/** Next to the disks already there. Without any, where the system inside needs no driver. */
export function slotForDisk(taken: Configuration): string | undefined {
  const used = disksOf(taken).filter(({ use }) => use.is === "data").map(({ slot }) => busOf(slot)), usual: Bus[] = taken.get(settings.system).startsWith("l2") ? ["scsi", "virtio", "sata", "ide"] : ["sata", "ide", "scsi", "virtio"];
  const count = (bus: Bus) => used.filter(other => other === bus).length;
  return usual.toSorted((a, b) => count(b) - count(a)).flatMap(bus => freeOn(bus, taken).slice(0, 1))[0];
}
/** `ide2` first, as Proxmox does. There is no drive for discs on VirtIO. */
export const slotForDisc = (taken: Configuration): string | undefined => (taken.options.ide2 === undefined ? "ide2" : busesForDiscs.flatMap(bus => freeOn(bus, taken).slice(0, 1))[0]);
/** For a disk that comes from another machine. An unplugged volume says nothing of the folder it would show up as, so it stays unplugged in a container. */
export const slotFor = ({ use }: Disk, kind: Machine["kind"], taken: Configuration): string | undefined => (kind === "virtualMachine" ? slotForDisk(taken) : taken.freeSlot(use.is === "unused" ? "unused" : "mp", 256));

/** The one a virtual machine starts from. */
export function startDisk(configuration: Configuration): string | undefined {
  const disks = disksOf(configuration).filter(({ use }) => use.is === "data").map(({ slot }) => slot), order = configuration.get(bootDevices);
  return order.length ? order.find(slot => disks.includes(slot)) : disks[0];
}
/** The one the machine starts from leads, whatever its bus. */
export const disksInOrder = (configuration: Configuration): Disk[] => {
  const start = startDisk(configuration), disks = disksOf(configuration);
  return [...disks.filter(({ slot }) => slot === start), ...disks.filter(({ slot }) => slot !== start)];
};

/** How much it holds. Nothing when nobody knows, or when it does not matter. */
export function shownSize(disk: Disk): number | undefined {
  // Whatever is asked for, Proxmox makes them of 4 MiB.
  if (disk.use.is === "firmware" || disk.use.is === "trusted") return isPlanned(disk) ? 4 * 1024 ** 2 : disk.size;
  // An empty drive may still have the size of its last disc written down. Copied from an image, a disk takes the size of the image.
  return (disk.use.is === "media" && !storageOf(disk)) || !disk.size ? undefined : disk.size;
}

/** A disk or a drive in the words of whoever uses the machine: its slot, what is in it, and what is set in an unusual way. */
export function wordsOf(own: Disk, configuration: Configuration): { title: string; facts: string[] } {
  const { slot, volume, use } = own, request = requestIn(volume), image = configuration.get(disk.importedImage(slot));
  const [title, content] = ((): [string, string] => {
    const said = request ? `À créer sur ${request.storage}` : volume;
    switch (use.is) {
      case "data": return [slot === "rootfs" ? "Disque système" : slot === startDisk(configuration) ? "Disque de démarrage" : "Disque de données", said];
      case "folder": return [use.path, said];
      case "firmware": return ["Disque UEFI", said];
      case "trusted": return [`Module TPM ${configuration.get(firmware.trustedModuleVersion).slice(1)}`, said];
      case "unused": return ["Disque débranché", said];
      case "media": return isCloudInit(own) ? ["Disque cloud-init", said] : ["Lecteur CD/DVD", volume === "none" ? "Vide" : volume === "cdrom" ? "Lecteur du serveur" : fileName(volume)];
    }
  })();
  return { title, facts: [slot, image ? `${content}, copie de ${fileName(image)}` : content, unusual(own, configuration).join(", ")].filter(Boolean) };
}

/** What is not as Proxmox usually has it, in a few words each. What matters most comes first: the end is cut when there is no room. */
function unusual(own: Disk, configuration: Configuration): string[] {
  const { slot, use } = own, get = <Value>(setting: (slot: string) => Parameters<typeof configuration.get<Value>>[0]) => configuration.get(setting(slot));
  if (use.is === "firmware") return configuration.get(firmware.hasSecureBootKeys) ? ["Clés Secure Boot"] : [];
  if (use.is !== "data" && use.is !== "folder") return [];
  const note = (words: string, isUnusual: boolean) => (isUnusual && words ? [words] : []), lists = get(disk.hasAccessLists);
  return [
    // Proxmox leaves the volumes of a container out unless told otherwise: worth saying, whoever chose it. A folder of the server never goes in.
    ...note("Hors sauvegardes", !get(disk.isBackedUp) && storageOf(own) !== undefined), ...note("Lecture seule", get(disk.isReadOnly)), ...note("Oublié à l’arrêt", get(disk.forgetsWrites)),
    ...(busOf(slot)
      ? [
          ...note(`Cache ${get(disk.cache)}`, get(disk.cache) !== "none"), ...note("TRIM", get(disk.discards)), ...note("SSD", get(disk.looksLikeSSD)), ...note("Thread dédié", get(disk.hasOwnThread)),
          ...note("Débit limité", diskLimits.some(limit => configuration.get(disk.limit(slot, limit)) !== null)), ...note(`E/S ${get(disk.asynchronousIO)}`, !!get(disk.asynchronousIO)), ...note(`N° ${get(disk.serial)}`, !!get(disk.serial)),
        ]
      : [...note(get(disk.mountOptions).join(", "), true), ...note("Quotas", get(disk.hasQuotas)), ...note(lists ? "ACL" : "Sans ACL", lists !== null)]),
    ...note("Non répliqué", !get(disk.isReplicated)), ...note("Partagé", get(disk.isShared)),
  ];
}

/** Where a disk can be moved: to another storage, or to its own when it is a file that can be written there in another format. */
export const destinationsOf = (own: Disk, machine: Machine, cluster: Cluster): Storage[] => diskStorages(cluster, machine).filter(({ name }) => name !== storageOf(own) || (formatOf(own) !== undefined && takesFormats(own, machine.kind)));
/** The volumes of a container are not files, and Proxmox writes what a TPM remembers in its own way. */
export const takesFormats = ({ use }: Disk, kind: Machine["kind"]): boolean => kind === "virtualMachine" && use.is !== "trusted";
/** Those a machine can hand a disk over to: of the same kind, on the same node. */
export const peersOf = (machine: Machine, { machines }: Cluster): Machine[] => machines.filter(({ kind, node, id, state }) => kind === machine.kind && node === machine.node && id !== machine.id && state.is !== "template");

/** What can be done to a disk besides its options. */
export type DiskCommand = "grow" | "move" | "give" | "unplug" | "destroy";
export type DiskSituation = {
  kind: Machine["kind"]; isOn: boolean; isBusy: boolean; isProtected: boolean;
  /** What is about to happen to the disk, that a job would get in the way of: made here and still to be applied, or waiting for a restart. */
  change: "unapplied" | "waitingForRestart" | undefined;
  hasOtherStorage: boolean; hasOtherMachine: boolean;
};
/** Why a command cannot be used now. */
export function obstacleTo(command: DiskCommand, { use }: Disk, { kind, isOn, isBusy, isProtected, change, hasOtherStorage, hasOtherMachine }: DiskSituation): string | undefined {
  if (command === "unplug" || command === "destroy") return isProtected ? "La machine est protégée" : undefined;
  if (command === "move" && !hasOtherStorage) return "Aucun autre stockage pour des disques";
  if (command === "give" && !hasOtherMachine) return kind === "container" ? "Aucun autre conteneur sur ce nœud" : "Aucune autre machine virtuelle sur ce nœud";
  // One that is unplugged is not in use.
  if (isOn && (command === "move" ? kind === "container" || use.is === "trusted" : command === "give" && use.is !== "unused")) return "Quand la machine est éteinte";
  // The job would work on the disk as it is, and the change would then bring back the old one.
  return change === "unapplied" ? "Appliquez d’abord les modifications" : change === "waitingForRestart" ? "Redémarrez d’abord la machine" : isBusy ? "Une tâche est en cours" : undefined;
}

/** The sizes a bar can give to a disk, in GiB: from what it has to all that its storage has left. @param current 0 for a disk that does not exist yet */
export const scaleOf = (current: number, free: number) => {
  const smallest = Math.floor(current) + 1, largest = Math.max(smallest, Math.floor(current + free)), more = Math.max(1, current / 4), round = [1, 2, 5, 10, 20, 50, 100].findLast(step => step <= more) ?? 1;
  return {
    current, free, smallest, largest,
    /** About a quarter more, in a round figure. */
    suggestion: Math.min(largest, Math.floor((current + more) / round) * round),
    /** The size under a point of a bar: a round number, and never finer than a point can point at. */
    at: (position: number, width: number) => {
      const step = [1, 2, 5, 10, 20, 50, 100, 200, 500, 1000].find(step => step >= largest / Math.max(1, width)) ?? 1000;
      return Math.min(largest, Math.max(smallest, Math.round(((position / Math.max(1, width)) * largest) / step) * step));
    },
  };
};
export type SizeScale = ReturnType<typeof scaleOf>;
export const gibibytes = (bytes: number | undefined): number => (bytes ?? 0) / gibibyte;
export const sizeWords = (own: Disk): string => (shownSize(own) ? amount(shownSize(own)!) : "");
