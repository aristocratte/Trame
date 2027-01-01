import * as v from "valibot";
import { text } from "./loose.ts";

const Interfaces = v.nullish(v.array(v.looseObject({
  hwaddr: v.nullish(text), "hardware-address": v.nullish(text), inet: v.nullish(text), inet6: v.nullish(text), "ip-addresses": v.nullish(v.array(v.object({ "ip-address": text }))),
})), []);

/**
 * What others can reach a machine at, IPv4 first.
 * @param configuration of the machine: bridges made inside it, by Docker for example, have hardware addresses Proxmox does not know, and are left out.
 */
export function readAddresses(interfaces: unknown, configuration: unknown): string[] {
  const settings = v.parse(v.record(v.string(), v.unknown()), configuration);
  const known = new Set(Object.entries(settings).flatMap(([name, value]) => (/^net\d+$/.test(name) ? (String(value).toLowerCase().match(/(?:[0-9a-f]{2}:){5}[0-9a-f]{2}/) ?? []) : [])));
  const found = v.parse(Interfaces, interfaces)
    .filter(card => known.has((card["hardware-address"] ?? card.hwaddr ?? "").toLowerCase()))
    // Older hosts give one of each family: `"inet": "192.168.1.46/24"`.
    .flatMap(card => card["ip-addresses"]?.map(entry => entry["ip-address"]) ?? [card.inet, card.inet6].flatMap(address => address?.split("/")[0] ?? []))
    .filter(address => !/^(127\.|169\.254\.|::1$|fe[89ab][0-9a-f]:)/i.test(address));
  return found.sort((a, b) => Number(a.includes(":")) - Number(b.includes(":")));
}
