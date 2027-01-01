import * as v from "valibot";
import { type Link, Unread } from "../servers/link.ts";
import { Fields } from "./configuration/fields.ts";
import { number, text } from "./loose.ts";

/** What goes in the configuration, `0000:01:00.0` or `046d:c52b`, and what it is. */
export type HostDevice = { id: string; name: string };
export type Bridge = { name: string; address: string | undefined; comment: string | undefined };

/** What a host has to offer when a machine is set up. */
export type HostOffer = {
  bridges: Bridge[];
  /** `host`, `x86-64-v2-AES`, `kvm64`… */
  processorModels: string[];
  /** `pc-q35-9.0`, `pc-i440fx-9.0`…, newest first. */
  chipsets: string[];
  pciDevices: HostDevice[];
  usbDevices: HostDevice[];
  /** Folders shared by name with virtual machines. Version 8.4 and later. */
  sharedFolders: string[];
  /** Devices known by one name in the whole cluster. */
  pciMappings: string[];
  usbMappings: string[];
};

const inOrder = new Intl.Collator("fr", { numeric: true }).compare;

/** What the account may not see is left empty rather than refused. */
export async function readingOffer(link: Link, node: string): Promise<HostOffer> {
  const host = ["nodes", node];
  const list = <Entry extends v.GenericSchema>(path: string[], entry: Entry): Promise<v.InferOutput<Entry>[]> =>
    link.get(path, entries => v.parse(v.array(entry), entries)).catch((error: unknown) => {
      if (error instanceof Unread && (error.refusal.kind === "forbidden" || error.refusal.kind === "rejected")) return [];
      throw error;
    });
  const named = (...parts: (string | null | undefined)[]) => parts.filter(Boolean).join(" ");
  const mapped = async (kind: string) => (await list(["cluster", "mapping", kind], v.object({ id: text, map: v.nullish(v.array(text), []) }))).filter(({ map }) => map.some(entry => Fields.read(entry).get("node") === node)).map(({ id }) => id).sort(inOrder);

  const [bridges, models, chipsets, pci, usb, sharedFolders, pciMappings, usbMappings] = await Promise.all([
    // Every version lists its bridges, to every account: a refusal here comes from a host that does not answer.
    link.get([...host, "network"], entries => v.parse(v.array(v.object({ iface: text, cidr: v.nullish(text), cidr6: v.nullish(text), comments: v.nullish(text) })), entries), { type: "any_bridge" }),
    list([...host, "capabilities", "qemu", "cpu"], v.object({ name: text })),
    list([...host, "capabilities", "qemu", "machines"], v.object({ id: text, version: text })),
    list([...host, "hardware", "pci"], v.object({ id: text, vendor_name: v.nullish(text), device_name: v.nullish(text) })),
    list([...host, "hardware", "usb"], v.object({ vendid: v.nullish(text), prodid: v.nullish(text), class: v.nullish(number), manufacturer: v.nullish(text), product: v.nullish(text) })),
    mapped("dir"), mapped("pci"), mapped("usb"),
  ]);
  const plugged = new Map<string, HostDevice>();
  for (const { vendid, prodid, class: kind, manufacturer, product } of usb) {
    const id = `${vendid}:${prodid}`;
    // What is plugged into a hub is listed apart. Two keys of the same model have the same identifier: the machine gets whichever is there.
    if (kind !== 9 && vendid && prodid && !plugged.has(id)) plugged.set(id, { id, name: named(manufacturer, product) || id });
  }
  return {
    bridges: bridges.map(({ iface, cidr, cidr6, comments }) => ({ name: iface, address: cidr ?? cidr6 ?? undefined, comment: comments?.trim() || undefined })).sort((a, b) => inOrder(a.name, b.name)),
    processorModels: models.map(({ name }) => name).sort(inOrder),
    // For the same version, q35 comes first.
    chipsets: chipsets.sort((a, b) => inOrder(b.version, a.version) || (a.id < b.id ? 1 : -1)).map(({ id }) => id),
    pciDevices: pci.map(({ id, vendor_name, device_name }) => ({ id, name: named(vendor_name, device_name) || id })),
    usbDevices: [...plugged.values()],
    sharedFolders, pciMappings, usbMappings,
  };
}
