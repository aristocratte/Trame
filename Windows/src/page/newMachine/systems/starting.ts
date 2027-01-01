import { free, type Storage } from "../../proxmox/cluster.ts";
import { cardSettings } from "../../proxmox/configuration/cards.ts";
import { Configuration } from "../../proxmox/configuration/configuration.ts";
import { bootDevices, container, disk, firmware, settings, virtual } from "../../proxmox/configuration/settings.ts";
import { isWindows, type System } from "./known.ts";

/** What a new machine is filled in with: what Proxmox would propose, except where that is poor for a home server. Nothing its host does not have. @property storage takes its disks @property isInCluster it may have to go on living on the processor of another host @property drivers the disc that lets Windows use VirtIO */
export type Supplies = { storage: Storage | undefined; bridge: string | undefined; isInCluster: boolean; drivers: string | undefined };

const gibibyte = 1024 ** 3, mebibyte = 1024 ** 2;
/** Of that many GiB, or of what there is left. */
function diskOf(size: number, storage: Storage | undefined): string | undefined {
  const room = storage?.usage ? Math.floor(free(storage.usage) / gibibyte) : 0;
  return storage && room > 0 ? `${storage.name}:${Math.min(size, room)}` : undefined;
}

export function containerOptions(system: System, { storage, bridge }: Supplies): Configuration {
  let options = new Configuration().with(settings.cores, 1).with(settings.memory, (system.memory ?? 512) * mebibyte).withOption("rootfs", diskOf(8, storage));
  if (bridge) options = options.with(cardSettings.name("net0"), "eth0").with(cardSettings.bridge("net0"), bridge).with(cardSettings.hasFirewall("net0"), true).with(cardSettings.address("net0", "container"), "dhcp");
  // Recent systems hang at sign-in without nesting.
  return options.with(container.isUnprivileged, true).with(container.allowsNesting, true).with(container.consoleMode, "shell").with(container.timezone, "host").with(settings.startsAtBoot, true);
}

/** @param installer nothing for a machine that starts from nothing */
export function virtualMachineOptions(system: System, { storage, bridge, isInCluster, drivers }: Supplies, installer: string | undefined): Configuration {
  // Windows only knows VirtIO with the drivers beside it.
  const extra = isWindows(system) && system.hardware === "ordinary" ? drivers : undefined, hardware = extra ? "virtIO" : system.hardware;
  const [slot, card] = ({ virtIO: ["scsi0", "virtio"], ordinary: ["sata0", "e1000e"], ancient: ["ide0", "rtl8139"] } as const)[hardware], volume = diskOf(isWindows(system) ? 64 : 32, storage);
  let options = new Configuration().with(settings.system, system.guest).with(virtual.processorModel, isInCluster ? "x86-64-v2-AES" : "host").with(settings.cores, 2).with(settings.memory, (system.memory ?? 2048) * mebibyte).with(virtual.diskController, "virtio-scsi-single");
  const load = (disc: string, drive: string) => (options = options.withOption(drive, `${disc},media=cdrom`));
  if (volume) options = options.withOption(slot, volume).with(disk.discards(slot), true).with(disk.hasOwnThread(slot), hardware === "virtIO");
  if (installer) load(installer, "ide2");
  if (extra) load(extra, "ide0");
  if (bridge) options = options.with(cardSettings.model("net0"), card).with(cardSettings.bridge("net0"), bridge).with(cardSettings.hasFirewall("net0"), true);
  if (system.guest === "win11") options = fitForWindows11(options, storage?.name);
  const order = [...new Set([slot, "ide2", "ide0", "net0"])].filter(name => options.options[name] !== undefined);
  return options.with(bootDevices, order).with(settings.startsAtBoot, true);
}
/** Its installer refuses anything less. */
function fitForWindows11(options: Configuration, storage: string | undefined): Configuration {
  const ready = options.with(virtual.chipset, "q35").with(virtual.firmware, "ovmf");
  // Proxmox knows how large they have to be.
  return storage ? ready.withOption("efidisk0", `${storage}:1`).with(firmware.diskSize, "4m").with(firmware.hasSecureBootKeys, true).withOption("tpmstate0", `${storage}:1`).with(firmware.trustedModuleVersion, "v2.0") : ready;
}
