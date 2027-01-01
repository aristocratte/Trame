import type { Parameters } from "../../../bridge.ts";
import { Configuration } from "./configuration.ts";
import { diskIn, disksOf } from "./disks.ts";
import { Fields } from "./fields.ts";
import { familyOf, layoutOf } from "./layout.ts";
import { bootDevices } from "./settings.ts";

/** What to send so that a configuration becomes another. */
export type Change = { values: Parameters; removals: string[] };

/** Written by Proxmox alone, or by a job made for it. */
const kept = new Set(["digest", "lock", "meta", "parent", "running-nets-host-mtu", "runningcpu", "runningmachine", "snapstate", "snaptime", "template", "unprivileged"]);
/** Proxmox lists unused disks and the memory of a hibernated machine itself. Both can be thrown away. */
const isOnlyForgotten = (option: string) => familyOf(option) === "unused" || option === "vmstate";

/** Leaves out what Proxmox computes, and what it would refuse or misunderstand. */
export function changeBetween(old: Configuration, wanted: Configuration): Change {
  const next = acceptable(wanted, old).options;
  return {
    values: Object.fromEntries(Object.entries(next).filter(([option, text]) => old.options[option] !== text && !kept.has(option) && !isOnlyForgotten(option)).sort(([a], [b]) => (a < b ? -1 : 1))),
    removals: Object.keys(old.options).filter(option => next[option] === undefined && !kept.has(option)).sort(),
  };
}

export const optionsIn = ({ values, removals }: Change): string[] => [...Object.keys(values), ...removals];

function acceptable(wanted: Configuration, old: Configuration): Configuration {
  let result = wanted;
  for (const [option, text] of Object.entries(wanted.options)) {
    if (old.options[option] === text || !layoutOf(option)) continue;
    const before = Fields.read(old.options[option]);
    let fields = Fields.read(text);
    // Refused by Proxmox: a name with nothing after it.
    for (const name of fields.names) if (fields.get(name) === "") fields = fields.with(name, undefined);
    if (["net", "ipconfig"].includes(familyOf(option))) {
      // A gateway only goes with a fixed address. Cloud-init gives up on both when it stands next to `dhcp`.
      for (const [address, gateway] of [["ip", "gw"], ["ip6", "gw6"]] as const) if (!fields.get(address)?.includes("/")) fields = fields.with(gateway, undefined);
    } else {
      const disk = diskIn(wanted, option);
      // This would not change its size, only what Proxmox believes it to be.
      if (disk && disk.volume === diskIn(old, option)?.volume) fields = fields.with("size", before.get("size"));
    }
    result = result.withOption(option, fields.matches(before) ? old.options[option] : fields.isEmpty ? undefined : fields.text);
  }
  // An order that names a device that is gone is refused.
  if (old.options.boot !== wanted.options.boot && Fields.read(wanted.options.boot).get("order") !== undefined) result = result.with(bootDevices, result.get(bootDevices).filter(device => wanted.options[device] !== undefined));
  // To forget an unused disk destroys it. One that is plugged in again leaves the list by itself.
  const plugged = new Set(disksOf(wanted).map(({ volume }) => volume));
  for (const slot of old.slots("unused")) if (wanted.options[slot] === undefined && plugged.has(diskIn(old, slot)?.volume ?? "")) result = result.withOption(slot, old.options[slot]);
  return result;
}
