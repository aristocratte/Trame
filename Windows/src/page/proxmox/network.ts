import * as v from "valibot";
import type { Parameters } from "../../bridge.ts";
import type { Link } from "../servers/link.ts";
import { taskIn } from "./calls.ts";
import { flag, number, text } from "./loose.ts";

/** A network interface of a host: a card that is really there, or something built on cards. */
export type Interface = {
  /** `vmbr0`, `eno1`, `bond0`, `eno1.10` */
  name: string;
  /** As Proxmox calls it. `OVSBridge`, `alias`… are read, and left alone. */
  kind: "eth" | "bridge" | "bond" | "vlan" | (string & {});
  /** Up right now, whatever is about to change. */
  isActive: boolean;
  startsWithHost: boolean;
  /** `192.168.1.125/24`. Empty: none. */
  address: string;
  gateway: string;
  address6: string;
  gateway6: string;
  /** Nothing: 1500. */
  mtu: number | null;
  comment: string;
  /** Of a bridge: the cards that lead out of the host. */
  ports: string[];
  /** Of a bridge: whether each machine can be on a VLAN of its own. */
  isVLANAware: boolean;
  /** Those it lets through: `2-4094`. Empty: all of them. */
  vlans: string;
  /** Of a bond: the cards that work as one. */
  members: string[];
  /** `active-backup`, `802.3ad`… */
  mode: string;
  /** For `balance-xor` and `802.3ad`: `layer2`, `layer2+3`, `layer3+4`. Empty: `layer2`. */
  hashPolicy: string;
  /** For `active-backup`: the member that works as long as it can. */
  primary: string;
  /** Of a VLAN: what it is on, and its number. A name like `eno1.10` already says both. */
  parent: string;
  tag: number | null;
};
export const newInterface = (kind: Interface["kind"], name = ""): Interface => ({ name, kind, isActive: false, startsWithHost: true, address: "", gateway: "", address6: "", gateway6: "", mtu: null, comment: "", ports: [], isVLANAware: false, vlans: "", members: [], mode: "active-backup", hashPolicy: "", primary: "", parent: "", tag: null });

/** The interfaces of a host as they are written, and what is written but not in use yet. @property pending the difference between the two, as `diff` shows it. Nothing when everything written is in use. */
export type HostNetwork = { interfaces: Interface[]; pending: string | undefined };

const maybe = v.nullish(text, ""), words = v.pipe(maybe, v.transform(list => list.split(" ").filter(Boolean)));
const Entries = v.array(v.object({
  iface: text, type: text, active: v.nullish(flag, false), autostart: v.nullish(flag, false), cidr: maybe, gateway: maybe, cidr6: maybe, gateway6: maybe, mtu: v.nullish(number, null), comments: maybe,
  bridge_ports: words, bridge_vlan_aware: v.nullish(flag, false), bridge_vids: maybe, slaves: words, bond_mode: v.nullish(text), bond_xmit_hash_policy: maybe, "bond-primary": maybe, "vlan-raw-device": maybe, "vlan-id": v.nullish(number, null),
}));
const path = (node: string, ...rest: string[]) => ["nodes", node, "network", ...rest];

export const readingNetwork = (link: Link, node: string): Promise<HostNetwork> =>
  link.get(path(node), (answer, { changes }) => ({
    interfaces: v.parse(Entries, answer).map((entry): Interface => ({
      name: entry.iface, kind: entry.type, isActive: entry.active, startsWithHost: entry.autostart, address: entry.cidr, gateway: entry.gateway, address6: entry.cidr6, gateway6: entry.gateway6, mtu: entry.mtu,
      // It ends with a new line that nobody typed.
      comment: entry.comments.trim(), ports: entry.bridge_ports, isVLANAware: entry.bridge_vlan_aware, vlans: entry.bridge_vids, members: entry.slaves, mode: entry.bond_mode ?? "active-backup", hashPolicy: entry.bond_xmit_hash_policy, primary: entry["bond-primary"], parent: entry["vlan-raw-device"], tag: entry["vlan-id"],
    })).sort((a, b) => a.name.localeCompare(b.name, "fr", { numeric: true })),
    pending: typeof changes === "string" && changes ? changes : undefined,
  }));

/** Those that say something, by the names of Proxmox. */
export function optionsOf(own: Interface): Parameters {
  const ofKind: Record<string, Record<string, string | undefined>> = {
    bridge: { bridge_ports: own.ports.join(" "), bridge_vlan_aware: own.isVLANAware ? "1" : "", bridge_vids: own.isVLANAware ? own.vlans : "" },
    bond: { slaves: own.members.join(" "), bond_mode: own.mode, bond_xmit_hash_policy: ["balance-xor", "802.3ad"].includes(own.mode) ? own.hashPolicy : "", "bond-primary": own.mode === "active-backup" ? own.primary : "" },
    vlan: own.name.includes(".") ? {} : { "vlan-raw-device": own.parent, "vlan-id": own.tag === null ? "" : String(own.tag) },
  };
  const all = { cidr: own.address, gateway: own.gateway, cidr6: own.address6, gateway6: own.gateway6, comments: own.comment, autostart: own.startsWithHost ? "1" : "", mtu: own.mtu === null ? "" : String(own.mtu), ...ofKind[own.kind] };
  return Object.fromEntries(Object.entries(all).filter((entry): entry is [string, string] => !!entry[1]));
}
// Written down, and not in use before `applyNetwork`.
export const addInterface = async (link: Link, node: string, own: Interface): Promise<void> => void (await link.send("POST", path(node), { iface: own.name, type: own.kind, ...optionsOf(own) }));
export async function changeInterface(link: Link, node: string, old: Interface, wanted: Interface): Promise<void> {
  // Proxmox works out how an address is given from what it is sent: all that stays goes along.
  const options = optionsOf(wanted), gone = Object.keys(optionsOf(old)).filter(name => options[name] === undefined);
  await link.send("PUT", path(node, old.name), { type: wanted.kind, ...options, ...(gone.length ? { delete: gone.join(",") } : {}) });
}
export const removeInterface = async (link: Link, node: string, name: string): Promise<void> => void (await link.send("DELETE", path(node, name)));
/** Puts to use all that has been written. @returns the task that does it */
export const applyNetwork = async (link: Link, node: string): Promise<string> => taskIn(await link.send("PUT", path(node)));
/** Goes back to what is in use. */
export const revertNetwork = async (link: Link, node: string): Promise<void> => void (await link.send("DELETE", path(node)));
