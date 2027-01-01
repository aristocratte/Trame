import * as v from "valibot";
import type { Link } from "../servers/link.ts";
import { pathOf } from "./calls.ts";
import type { Machine } from "./cluster.ts";
import { isCloudInit } from "./configuration/disks.ts";
import { flag, text } from "./loose.ts";

/** What stands in the way of a virtual machine that would go to another node. */
export type Outlook = {
  /** What each node lacks, storages and devices, for those that lack something. */
  missing: Record<string, string[]>;
  /** Devices of this node plugged into the machine, which stay here: `hostpci0`, `usb0`. */
  devices: string[];
  /** The disc in its drive, when it is on a storage of this node alone: `local:iso/debian.iso`. */
  disc: string | undefined;
};

const names = v.nullish(v.array(text), []);
const Answer = v.object({
  not_allowed_nodes: v.nullish(v.record(v.string(), v.object({ unavailable_storages: names, "unavailable-resources": names })), {}),
  local_resources: names, "mapped-resource-info": v.nullish(v.record(v.string(), v.unknown()), {}),
  local_disks: v.nullish(v.array(v.object({ volid: text, cdrom: v.nullish(flag, false) })), []),
});

/** Nothing for a container, of which Proxmox says nothing before version 9. */
export async function readingOutlook(link: Link, machine: Machine): Promise<Outlook | undefined> {
  if (machine.kind === "container") return undefined;
  return link.get([...pathOf(machine), "migrate"], answer => {
    const told = v.parse(Answer, answer), lacks: [string, string[]][] = Object.entries(told.not_allowed_nodes).map(([node, lack]) => [node, [...lack.unavailable_storages, ...lack["unavailable-resources"]]]);
    return {
      missing: Object.fromEntries(lacks.filter(([, names]) => names.length)),
      // Those that are mapped are known to the other nodes too.
      devices: told.local_resources.filter(device => !(device in told["mapped-resource-info"])),
      // The drive of cloud-init is made again over there.
      disc: told.local_disks.find(({ volid, cdrom }) => cdrom && !isCloudInit({ volume: volid }))?.volid,
    };
  });
}
