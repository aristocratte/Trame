import type { Machine } from "../cluster.ts";
import type { Configuration, Setting } from "./configuration.ts";
import { Fields } from "./fields.ts";
import { field, spellings } from "./setting.ts";

type Kind = Machine["kind"];

/** A network card Proxmox gave to a machine. */
export type Card = {
  /** `net0` */
  slot: string;
  /** `eth0` inside a container, or the model a virtual machine sees: `virtio`. */
  name: string;
  /** Empty until Proxmox has made one up. */
  hardwareAddress: string;
  bridge: string;
  vlan: number | null;
  hasFirewall: boolean;
  isUnplugged: boolean;
  /** `dhcp`, or `192.168.1.74/24`. Empty when Proxmox leaves it to the machine. */
  address: string;
};

const { text, flag, maybeCount, limit } = spellings;
const models = new Set(["e1000", "e1000-82540em", "e1000-82544gc", "e1000-82545em", "e1000e", "i82551", "i82557b", "i82559er", "ne2k_isa", "ne2k_pci", "pcnet", "rtl8139", "virtio", "vmxnet3"]);

/** One of those known, whose address may be half typed, or anything that has a hardware address for a value. */
const isModel = (name: string, fields: Fields): boolean => models.has(name) || (name !== "macaddr" && /^[0-9a-f]{2}(:[0-9a-f]{2}){5}$/i.test(fields.get(name) ?? ""));

/** A virtual machine's card names its model by its hardware address, `virtio=BC:24:11:4A:7E:BB`, or says `model=virtio`, or just `virtio`. */
export function modelOf(fields: Fields): { name: string; address: string | undefined } | undefined {
  const said = fields.get("model") ?? fields.get(), name = said ?? fields.names.find(name => isModel(name, fields));
  return name === undefined ? undefined : { name, address: fields.get(said === undefined ? name : "macaddr") };
}

/** Writes the model and the address the way Proxmox does, ahead of everything else. */
function withModel(fields: Fields, name: string, address: string | undefined): Fields {
  const bare = ["model", "macaddr", ...fields.names.filter(name => isModel(name, fields))].reduce((left, name) => left.with(name, undefined), fields).with(undefined, undefined);
  return address ? bare.ledBy(address, name) : bare.ledBy(name);
}

/** For a virtual machine, cloud-init applies the addresses: they are written apart. */
const addressing = (slot: string, kind: Kind) => (kind === "container" ? slot : `ipconfig${slot.slice(3)}`);

/** What can be set on one network card, whose slot is given: `net0`. */
export const cardSettings = {
  /** Empty: plugged into nothing. */
  bridge: (slot: string) => field(slot, "bridge", "", text),
  /** VLANs that pass through: `10;20;100-110`. */
  trunks: (slot: string) => field(slot, "trunks", "", { read: value => value, write: value => value.replaceAll(",", ";") || undefined }),
  /** Virtual machines only, and the first thing to set on a new card. */
  model: (slot: string): Setting<string> => ({
    id: `${slot}.model`, option: slot,
    read: ({ options }) => modelOf(Fields.read(options[slot]))?.name ?? "virtio",
    write: (configuration, model) => configuration.edit(slot, fields => withModel(fields, model || "virtio", modelOf(fields)?.address)),
  }),
  /** Empty: Proxmox makes one up. */
  hardwareAddress: (slot: string, kind: Kind): Setting<string> =>
    kind === "container"
      ? field(slot, "hwaddr", "", text)
      : {
          id: `${slot}.macaddr`, option: slot,
          read: ({ options }) => modelOf(Fields.read(options[slot]))?.address ?? "",
          write: (configuration, address) => configuration.edit(slot, fields => withModel(fields, modelOf(fields)?.name ?? "virtio", address)),
        },
  /** `eth0`: its name inside a container, which has to have one. */
  name: (slot: string) => field(slot, "name", "", text),
  /** `dhcp`, `manual` or `192.168.1.74/24`. Cloud-init knows no `manual`. Empty: nothing is set. */
  address: (slot: string, kind: Kind) => field(addressing(slot, kind), "ip", "", text),
  /** Only sent with a fixed address. */
  gateway: (slot: string, kind: Kind) => field(addressing(slot, kind), "gw", "", text),
  address6: (slot: string, kind: Kind) => field(addressing(slot, kind), "ip6", "", text),
  gateway6: (slot: string, kind: Kind) => field(addressing(slot, kind), "gw6", "", text),
  hasFirewall: (slot: string) => field(slot, "firewall", false, flag),
  /** As if the cable had been pulled. */
  isUnplugged: (slot: string) => field(slot, "link_down", false, flag),
  /** The host sets the address, for a container that cannot do it itself. Version 9.1 and later. */
  isAddressedByHost: (slot: string) => field(slot, "host-managed", false, flag),
  /** 1 to 4094. */
  vlan: (slot: string) => field(slot, "tag", null, maybeCount),
  /** Nothing: that of the bridge. On a virtual machine, for `virtio` cards only. */
  mtu: (slot: string) => field(slot, "mtu", null, maybeCount),
  /** Virtual machines only. */
  queues: (slot: string) => field(slot, "queues", null, maybeCount),
  /** Megabytes per second. */
  rate: (slot: string) => field(slot, "rate", null, limit),
};

export const cardsOf = (configuration: Configuration, kind: Kind): Card[] =>
  configuration.slots("net").map(slot => {
    const address = configuration.get(cardSettings.address(slot, kind));
    return {
      slot,
      name: configuration.get(kind === "container" ? cardSettings.name(slot) : cardSettings.model(slot)) || slot,
      hardwareAddress: configuration.get(cardSettings.hardwareAddress(slot, kind)),
      bridge: configuration.get(cardSettings.bridge(slot)), vlan: configuration.get(cardSettings.vlan(slot)),
      hasFirewall: configuration.get(cardSettings.hasFirewall(slot)), isUnplugged: configuration.get(cardSettings.isUnplugged(slot)),
      address: address === "manual" ? "" : address,
    };
  });
