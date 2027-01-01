import {
  ArrowDownUp, ArrowLeftRight, Cable, CircuitBoard, ClipboardCopy, Cloud, Copy, Cpu, Dices, Disc, EyeOff, Flag, Folder, Gauge, Grid3x3, HardDrive, IdCard, KeyRound, Layers, type LucideIcon, MemoryStick, Minimize2, Monitor, Network, Pin, PlugZap, Printer, Puzzle, Ruler,
  Scale, ShieldCheck, SquareSplitHorizontal, SquareTerminal, Timer, Usb, Volume2, Waypoints,
} from "lucide-react";
import type { Machine } from "../../proxmox/cluster.ts";
import { cardSettings } from "../../proxmox/configuration/cards.ts";
import type { Setting } from "../../proxmox/configuration/configuration.ts";
import { Fields } from "../../proxmox/configuration/fields.ts";
import { container, device, disk, firmware, settings, virtual } from "../../proxmox/configuration/settings.ts";
import { type AnyOption, option } from "../option.ts";
import { processorFlags } from "./processor.ts";

// Everything that can be set on the page of the hardware, under the words people look for it with.

/** A part of the `cpu` option. Empty when it is not written. */
const inProcessor = (name: string, tidy = (text: string) => text): Setting<string> => ({
  id: `cpu.${name}`, option: "cpu",
  read: ({ options }) => Fields.read(options.cpu).get(name) ?? "",
  write: (configuration, text) => configuration.edit("cpu", fields => fields.with(name, tidy(text) || undefined)),
});

export const processor = {
  cores: option(settings.cores, "Cœurs", Cpu, "processeur cpu vcpu cores threads"),
  everyCore: option({ ...settings.cores, id: "cores.all" }, "Tous les cœurs de l’hôte", Grid3x3, "cores illimité sans limite"),
  limit: option(settings.processorLimit, "Limite de calcul", Gauge, "cpulimit cpu processeur plafond"),
  weight: option(settings.processorWeight, "Priorité de calcul", Scale, "cpuunits cpu processeur poids unités"),
  model: option(virtual.processorModel, "Type de processeur", Cpu, "cpu type modèle host kvm64 x86-64-v2-AES x86-64-v3 migration"),
  sockets: option(virtual.sockets, "Sockets", SquareSplitHorizontal, "socket cpu topologie licence"),
  plugged: option(virtual.pluggedProcessors, "Cœurs au départ", PlugZap, "vcpus démarrage hotplug à chaud"),
  numa: option(virtual.hasNUMA, "NUMA", Waypoints, "nœuds mémoire hotplug"),
  hidden: option(virtual.hidesHypervisor, "Cacher la virtualisation", EyeOff, "hidden kvm hyperviseur nvidia pilote"),
  /** Proxmox takes twelve letters and figures at most. */
  vendor: option(inProcessor("hv-vendor-id", text => text.replace(/[^a-z0-9]/gi, "").slice(0, 12)), "Identité Hyper-V", IdCard, "hyper-v vendor id nvidia windows"),
  addressing: option(inProcessor("phys-bits"), "Adresses mémoire", Ruler, "phys-bits physical bits adressage"),
  affinity: option(virtual.processorAffinity, "Affinité", Pin, "affinity cpuset épingler threads cœurs de l’hôte"),
  flags: option(virtual.processorFlags, "Drapeaux", Flag, `flags cpu processeur spectre meltdown ${processorFlags.map(({ name }) => name).join(" ")}`),
};

export const memory = {
  size: option(settings.memory, "Mémoire", MemoryStick, "ram memory taille"),
  swap: option(container.swap, "Swap", ArrowLeftRight, "échange mémoire virtuelle disque"),
  squeeze: option(virtual.minimumMemory, "Mémoire réductible", Minimize2, "balloon ballooning ballon minimum minimale garantie"),
  shares: option(virtual.memoryShares, "Priorité mémoire", Scale, "shares poids ballon"),
  balloon: option({ ...virtual.minimumMemory, id: "balloon.device" }, "Ballon", ArrowDownUp, "balloon ballooning périphérique pilote virtio"),
  pages: option(virtual.hugePages, "Grandes pages", Layers, "hugepages huge pages 2 Mo 1 Go"),
  keepsPages: option(virtual.keepsHugePages, "Garder les grandes pages", Layers, "keephugepages hugepages"),
  /** Version 9.1 and later. */
  merges: option(virtual.mergesMemory, "Partager les pages identiques", Copy, "ksm allow-ksm"),
};

export const drives = {
  disks: option(disk.volume("scsi0"), "Disques", HardDrive, "disque dur hard disk stockage storage volume scsi virtio sata ide agrandir resize déplacer move cache discard trim ssd iothread aio backup replicate lecture seule débit"),
  discs: option(disk.media("ide2"), "Lecteur CD/DVD", Disc, "iso cdrom image installation éjecter"),
  cloudInit: option(disk.volume("ide2"), "Disque cloud-init", Cloud, "cloudinit nocloud lecteur drive"),
  trusted: option(firmware.trustedModuleVersion, "Module TPM", ShieldCheck, "tpmstate0 windows 11 bitlocker"),
  volumes: option(disk.volume("rootfs"), "Disque système et volumes", HardDrive, "disque stockage rootfs mp0 point de montage mount bind dossier partagé agrandir resize déplacer move quota acl noatime backup replicate"),
};
export const cards = option(cardSettings.bridge("net0"), "Cartes réseau", Network, "network interface ethernet eth0 bridge pont vmbr vlan tag trunk mac adresse ip dhcp slaac passerelle gateway firewall pare-feu câble link rate débit mtu multiqueue");

export const display = {
  display: option(virtual.display, "Affichage", Monitor, "vga carte graphique écran display graphics gpu std virtio virgl 3d spice qxl vmware cirrus terminal série serial none"),
  memory: option(virtual.displayMemory, "Mémoire vidéo", MemoryStick, "vga memory vram résolution affichage"),
  clipboard: option(virtual.displayClipboard, "Presse-papiers", ClipboardCopy, "clipboard copier coller vnc spice affichage"),
};
export const board = {
  firmware: option(virtual.firmware, "Micrologiciel", MemoryStick, "bios uefi ovmf seabios efi firmware carte mère"),
  chipset: option(virtual.chipset, "Chipset", CircuitBoard, "machine q35 i440fx pcie version carte mère motherboard"),
  iommu: option(virtual.virtualIOMMU, "vIOMMU", Waypoints, "iommu virtuelle vfio passthrough intel virtio"),
  controller: option(virtual.diskController, "Contrôleur SCSI", Cable, "scsihw disques lsi virtio single megaraid pvscsi contrôleur"),
  disk: option(disk.volume("efidisk0"), "Disque UEFI", HardDrive, "efidisk0 efi vars ovmf"),
  keys: option(firmware.hasSecureBootKeys, "Clés Secure Boot", KeyRound, "secure boot pre-enrolled-keys microsoft"),
};

/** What a machine can be given besides its disks and its network cards. `node` is a file of `/dev` on the server, for a container. */
export type DeviceKind = "usb" | "pci" | "serial" | "parallel" | "sound" | "random" | "watchdog" | "folder" | "node";
/** @property family `usb` in `usb0` */
export const deviceKinds: Record<DeviceKind, { title: string; icon: LucideIcon; family: string; option: AnyOption }> = {
  usb: { title: "Périphérique USB", icon: Usb, family: "usb", option: option(device.usb("usb0"), "Périphérique USB", Usb, "usb0 passthrough clé zigbee spice") },
  pci: { title: "Périphérique PCI", icon: Puzzle, family: "hostpci", option: option(device.pci("hostpci0"), "Périphérique PCI", Puzzle, "hostpci passthrough gpu carte graphique vfio mdev iommu") },
  serial: { title: "Port série", icon: SquareTerminal, family: "serial", option: option(device.serialPort("serial0"), "Port série", SquareTerminal, "serial console socket ttyS0") },
  parallel: { title: "Port parallèle", icon: Printer, family: "parallel", option: option(device.serialPort("parallel0"), "Port parallèle", Printer, "parallel parport imprimante") },
  sound: { title: "Carte son", icon: Volume2, family: "audio", option: option(device.soundCard, "Carte son", Volume2, "audio audio0 hda") },
  random: { title: "Générateur aléatoire", icon: Dices, family: "rng", option: option(device.randomSource, "Générateur aléatoire", Dices, "rng rng0 virtio entropie urandom hwrng") },
  watchdog: { title: "Chien de garde", icon: Timer, family: "watchdog", option: option(device.watchdogAction, "Chien de garde", Timer, "watchdog i6300esb redémarrer bloquée") },
  folder: { title: "Dossier partagé", icon: Folder, family: "virtiofs", option: option(device.sharedFolder("virtiofs0"), "Dossier partagé", Folder, "virtiofs virtio-fs partage directory mapping") },
  node: { title: "Périphérique du serveur", icon: Usb, family: "dev", option: option(device.path("dev0"), "Périphérique du serveur", Usb, "dev0 device passthrough gpu dri renderD128 ttyUSB0 usb zigbee tun") },
};
export const devicesFor = (kind: Machine["kind"]): DeviceKind[] => (kind === "container" ? ["node"] : (Object.keys(deviceKinds) as DeviceKind[]).filter(device => device !== "node"));

/** What the search finds on this page. */
export const hardwareEntries = (kind: Machine["kind"]): AnyOption[] => {
  const { merges: _, swap, size, ...virtualMemory } = memory, { cores, everyCore, limit, weight, ...virtualProcessor } = processor, { volumes, ...virtualDrives } = drives, devices = devicesFor(kind).map(device => deviceKinds[device].option);
  return kind === "container"
    ? [cores, everyCore, limit, weight, size, swap, volumes, cards, ...devices]
    : [cores, limit, weight, ...Object.values(virtualProcessor), size, ...Object.values(virtualMemory), ...Object.values(virtualDrives), cards, ...Object.values(display), ...Object.values(board), ...devices];
};
