import { amount, amountOf, number } from "../design/format.ts";
import type { Machine, Usage } from "../proxmox/cluster.ts";
import type { Card } from "../proxmox/configuration/cards.ts";
import type { Configuration } from "../proxmox/configuration/configuration.ts";
import { type Disk, disksOf, storageOf } from "../proxmox/configuration/disks.ts";
import { Fields } from "../proxmox/configuration/fields.ts";
import { container, settings, virtual } from "../proxmox/configuration/settings.ts";
import type { Choice } from "../design/controls.tsx";

// The setup of a machine in a few words, one line for each part.

/** `6 cœurs, host`, `2 × 4 cœurs, limite 1,5` */
export function processorWords(configuration: Configuration, kind: Machine["kind"]): string {
  const isVirtual = kind === "virtualMachine", cores = configuration.get(settings.cores) ?? (isVirtual ? 1 : null);
  if (cores === null) return "Tous ceux de l’hôte";
  const sockets = isVirtual ? configuration.get(virtual.sockets) : 1, limit = configuration.get(settings.processorLimit);
  return [
    `${sockets > 1 ? `${sockets} × ` : ""}${cores}\u00A0${cores * sockets < 2 ? "cœur" : "cœurs"}`,
    isVirtual && configuration.get(virtual.processorModel),
    limit && `limite ${number(limit)}`,
  ].filter(Boolean).join(", ");
}

/** `2 à 10 Go`, `4 Go, swap 188 / 512 Mo`. @param used what a container that is on takes of its swap */
export function memoryWords(configuration: Configuration, kind: Machine["kind"], used?: Usage): string {
  const memory = configuration.get(settings.memory);
  if (kind === "container") {
    const swap = configuration.get(container.swap);
    return [amount(memory), used ? `swap ${amountOf(used.used, used.total)}` : swap > 0 && `swap ${amount(swap)}`].filter(Boolean).join(", ");
  }
  const least = configuration.get(virtual.minimumMemory);
  return least && least < memory ? `${amount(least)} à ${amount(memory)}` : amount(memory);
}

/** Those that hold data: not the installers, nor the small ones the firmware keeps. */
export const dataDisks = (configuration: Configuration): Disk[] => disksOf(configuration).filter(({ use }) => use.is === "data" || use.is === "folder");

/** `80 Go sur local-lvm`, `3 disques, 240 Go` */
export function diskWords(configuration: Configuration): string {
  const disks = dataDisks(configuration), [first] = disks, size = amount(disks.reduce((sum, disk) => sum + (disk.size ?? 0), 0));
  return !first ? "Aucun" : disks.length > 1 ? `${disks.length} disques, ${size}` : [size, storageOf(first)].filter(Boolean).join(" sur ");
}

/** `eth0 sur vmbr0, VLAN 20` */
export const cardWords = ({ name, bridge, vlan }: Card): string => `${name}${bridge ? ` sur ${bridge}` : ", sans pont"}${vlan ? `, VLAN ${vlan}` : ""}`;

/** When it was made, in seconds. Only virtual machines remember. */
export const birthOf = (configuration: Configuration): number | undefined => Number(Fields.read(configuration.options.meta).get("ctime")) || undefined;

/** The systems Proxmox knows by name. */
export const virtualSystems: Choice[] = [
  { value: "l26", title: "Linux" }, { value: "win11", title: "Windows 11" }, { value: "win10", title: "Windows 10" }, { value: "win8", title: "Windows 8" }, { value: "win7", title: "Windows 7" },
  { value: "w2k8", title: "Windows Server 2008" }, { value: "wvista", title: "Windows Vista" }, { value: "w2k3", title: "Windows Server 2003" }, { value: "wxp", title: "Windows XP" }, { value: "w2k", title: "Windows 2000" },
  { value: "l24", title: "Linux 2.4" }, { value: "solaris", title: "Solaris" }, { value: "other", title: "Autre" },
];
export const containerSystems: Choice[] = [
  { value: "debian", title: "Debian" }, { value: "ubuntu", title: "Ubuntu" }, { value: "alpine", title: "Alpine" }, { value: "archlinux", title: "Arch Linux" }, { value: "fedora", title: "Fedora" }, { value: "centos", title: "CentOS" },
  { value: "opensuse", title: "openSUSE" }, { value: "nixos", title: "NixOS" }, { value: "gentoo", title: "Gentoo" }, { value: "devuan", title: "Devuan" }, { value: "unmanaged", title: "Autre" },
];
export const systemName = (configuration: Configuration): string => {
  const system = configuration.options.ostype;
  return system === undefined ? "" : ([...virtualSystems, ...containerSystems].find(({ value }) => value === system)?.title ?? system);
};
