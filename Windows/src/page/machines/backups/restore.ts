import type { Parameters } from "../../../bridge.ts";
import { Configuration } from "../../proxmox/configuration/configuration.ts";
import { disksOf, storageOf } from "../../proxmox/configuration/disks.ts";
import { Fields } from "../../proxmox/configuration/fields.ts";

/** From the text of a configuration file. The snapshots that can follow, each under its `[name]`, are left out. */
export function readHeld(file: string): Configuration {
  const lines = file.split("\n"), end = lines.findIndex(line => line.startsWith("["));
  return new Configuration(Object.fromEntries(lines.slice(0, end < 0 ? undefined : end).flatMap(line => {
    const [, name, value] = line.match(/^([a-z][a-z0-9_-]*):\s*(\S.*)$/) ?? [];
    return name && value ? [[name, value]] : [];
  })));
}

/**
 * Asks for each volume of a container where it was, as Proxmox does by itself for a virtual machine.
 * For a container it only reads the sizes and the folders, and makes all the volumes on one storage: `local`, unless told.
 */
export function placesOf(held: Configuration): { storage?: string; volumes?: Parameters } {
  const volumes = disksOf(held).filter(({ use }) => use.is === "data" || use.is === "folder"), storages = [...new Set(volumes.flatMap(volume => storageOf(volume) ?? []))];
  if (storages.length < 2) return storages[0] ? { storage: storages[0] } : {};
  return {
    volumes: Object.fromEntries(volumes.map(volume => {
      const fields = Fields.read(held.options[volume.slot]), storage = storageOf(volume);
      // `local-lvm:32.0` asks for a new volume of 32 GiB.
      return [volume.slot, !storage || volume.size === undefined ? fields.text : fields.with(undefined, `${storage}:${volume.size / 1024 ** 3}`).with("volume", undefined).with("size", undefined).text];
    })),
  };
}
