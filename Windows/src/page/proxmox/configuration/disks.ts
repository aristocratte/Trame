import type { Configuration } from "./configuration.ts";
import { Fields } from "./fields.ts";
import { familyOf, layoutOf, mainOf } from "./layout.ts";

/** A disk or a drive plugged into a machine. */
export type Disk = {
  /** Where it is plugged in: `rootfs`, `mp0`, `scsi0`. */
  slot: string;
  /** `local-lvm:vm-109-disk-0`, a path on the host, or `none` for a drive with nothing in it. */
  volume: string;
  /** In bytes. Nothing when Proxmox does not manage it. */
  size: number | undefined;
  /** `folder` shows up as `path` inside a container. `firmware` keeps the variables of UEFI, `trusted` what a TPM remembers. `unused` is unplugged, and still takes space. */
  use: { is: "data" | "media" | "firmware" | "trusted" | "unused" } | { is: "folder"; path: string };
};

export const diskFormats = ["qcow2", "raw", "vmdk"] as const;
export type DiskFormat = (typeof diskFormats)[number];

/** The buses a virtual machine's disk can be on, with how many each takes. */
export const buses = { virtio: 16, scsi: 31, sata: 6, ide: 4 } as const;
export type Bus = keyof typeof buses;
export const isBus = (family: string): family is Bus => family in buses;

const gibibyte = 1024 ** 3;

/** Nothing for a path on the host or an empty drive. */
export const storageOf = ({ volume }: Pick<Disk, "volume">): string | undefined => (volume.startsWith("/") || !volume.includes(":") ? undefined : volume.slice(0, volume.indexOf(":")));
const asked = (volume: string): number | undefined => {
  const match = volume.match(/^[^/:\s]+:(\d+(?:\.\d+)?)$/);
  return match ? Number(match[1]) : undefined;
};
/** Asked for and not made yet: `local-lvm:32` for one of 32 GiB, `local-lvm:cloudinit` for a cloud-init drive. */
export const isPlanned = ({ volume }: Pick<Disk, "volume">): boolean => asked(volume) !== undefined || volume.endsWith(":cloudinit");
/** The drive from which cloud-init reads its settings: `local-lvm:vm-110-cloudinit`. */
export const isCloudInit = ({ volume }: Pick<Disk, "volume">): boolean => /[:/](?:vm-\d+-)?cloudinit(?:\.[a-z0-9]+)?$/.test(volume);
/** Proxmox can only make a disk larger, never smaller. */
export const canGrow = (disk: Disk): boolean => storageOf(disk) !== undefined && disk.size !== undefined && !isPlanned(disk) && (disk.use.is === "data" || disk.use.is === "folder");
/** When it is a file: `nas:110/vm-110-disk-0.qcow2`. Nothing for a volume of LVM, of ZFS…, which holds it as it is. */
export const formatOf = (disk: Disk): DiskFormat | undefined => (storageOf(disk) === undefined ? undefined : diskFormats.find(format => disk.volume.endsWith(`.${format}`)));

/** Nothing when nothing is plugged in there, or when it is no place for a disk. */
export function diskIn(configuration: Configuration, slot: string): Disk | undefined {
  const fields = Fields.read(configuration.options[slot]), layout = layoutOf(slot), volume = layout && mainOf(layout, fields);
  const use = volume === undefined ? undefined : useOf(volume, slot, fields);
  if (volume === undefined || !use) return undefined;
  // Proxmox does not look at the size asked for the disk of a firmware or of a TPM.
  const wanted = use.is === "firmware" || use.is === "trusted" ? undefined : asked(volume);
  return { slot, volume, size: sizeOf(fields.get("size")) ?? (wanted === undefined ? undefined : Math.round(wanted * gibibyte)), use };
}

function useOf(volume: string, slot: string, fields: Fields): Disk["use"] | undefined {
  const family = familyOf(slot);
  switch (family) {
    case "rootfs": return { is: "data" };
    case "mp": return { is: "folder", path: fields.get("mp") ?? "" };
    case "efidisk": return { is: "firmware" };
    case "tpmstate": return { is: "trusted" };
    case "unused": return { is: "unused" };
  }
  return isBus(family) ? { is: fields.get("media") === "cdrom" || isCloudInit({ volume }) ? "media" : "data" } : undefined;
}

/** Disks and drives, those that hold the system first, those unplugged last. */
export function disksOf(configuration: Configuration): Disk[] {
  const slots = ["rootfs", ...["mp", ...Object.keys(buses), "efidisk", "tpmstate"].flatMap(family => configuration.slots(family))];
  const plugged = slots.flatMap(slot => diskIn(configuration, slot) ?? []), volumes = new Set(plugged.map(({ volume }) => volume));
  // One just plugged in again is still in the list of unused ones, until Proxmox takes it out.
  return [...plugged, ...configuration.slots("unused").flatMap(slot => diskIn(configuration, slot) ?? []).filter(({ volume }) => !volumes.has(volume))];
}

/** `32G`, `512M`, `4194304`. */
export function sizeOf(text: string | undefined): number | undefined {
  const match = text?.match(/^(\d+(?:\.\d+)?)([KMGT]?)(?:iB)?$/);
  return match ? Math.round(Number(match[1]) * 1024 ** ["", "K", "M", "G", "T"].indexOf(match[2] ?? "")) : undefined;
}

/** The volumes that go wherever the machine goes: all but the discs in its drives. */
export const carriedVolumes = (configuration: Configuration): Disk[] => disksOf(configuration).filter(disk => storageOf(disk) !== undefined && (disk.use.is !== "media" || isCloudInit(disk)));
/** The disks that belong to the machine and follow it, unlike an installer in its drive. */
export const ownDisks = (configuration: Configuration): Disk[] => disksOf(configuration).filter(disk => storageOf(disk) !== undefined && ["data", "folder", "unused"].includes(disk.use.is));
export const sizeOfAll = (disks: Disk[]): number => disks.reduce((sum, { size }) => sum + (size ?? 0), 0);
export const storagesOf = (disks: Disk[]): string[] => [...new Set(disks.flatMap(disk => storageOf(disk) ?? []))].sort();
