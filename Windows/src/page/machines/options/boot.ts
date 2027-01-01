import type { Configuration } from "../../proxmox/configuration/configuration.ts";
import { disksOf, isCloudInit } from "../../proxmox/configuration/disks.ts";
import { bootDevices, device } from "../../proxmox/configuration/settings.ts";

/** What a virtual machine tries to start from, in order, and what it could start from. */
export function bootSequence(configuration: Configuration): { tried: string[]; others: string[] } {
  // Disks, drives, cards, then the devices of the host. A cloud-init drive never starts anything.
  const disks = disksOf(configuration).filter(disk => !isCloudInit(disk)), of = (use: string) => disks.filter(disk => disk.use.is === use).map(({ slot }) => slot);
  const candidates = [...of("data"), ...of("media"), ...configuration.slots("net"), ...configuration.slots("usb").filter(slot => configuration.get(device.usb(slot)) !== "spice"), ...configuration.slots("hostpci")];
  const tried = configuration.get(bootDevices).filter(slot => candidates.includes(slot));
  return { tried, others: candidates.filter(slot => !tried.includes(slot)) };
}
