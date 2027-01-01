import { Cable, Link, type LucideIcon, Network, Tag, Waypoints } from "lucide-react";
import type { HostNetwork, Interface } from "../../proxmox/network.ts";

const kinds: Record<string, { nature: string; newcomer: string; icon: LucideIcon }> = {
  eth: { nature: "Carte réseau", newcomer: "Nouvelle interface", icon: Cable }, bridge: { nature: "Pont", newcomer: "Nouveau pont", icon: Waypoints },
  bond: { nature: "Agrégat", newcomer: "Nouvel agrégat", icon: Link }, vlan: { nature: "VLAN", newcomer: "Nouveau VLAN", icon: Tag },
};
/** What it is, in a word, and before it has a name. */
export const wordsFor = ({ kind }: Pick<Interface, "kind">) => kinds[kind] ?? { nature: kind, newcomer: "Nouvelle interface", icon: Network };
/** Those that can be set from here. */
export const isKnown = ({ kind }: Interface): boolean => kind in kinds;
export const addressesOf = ({ address, address6 }: Interface): string[] => [address, address6].filter(Boolean);

/** `vmbr2` */
export function freeName({ interfaces }: HostNetwork, family: string): string {
  const taken = new Set(interfaces.map(({ name }) => name));
  let rank = 0;
  while (taken.has(`${family}${rank}`)) rank += 1;
  return `${family}${rank}`;
}
/** What a bridge or a bond could be built on: nothing else holds it already. */
export function freeFor({ interfaces }: HostNetwork, own: Interface): string[] {
  const held = new Set(interfaces.filter(({ name }) => name !== own.name).flatMap(({ ports, members }) => [...ports, ...members]));
  return interfaces.filter(({ name, kind }) => name !== own.name && !held.has(name) && (kind === "eth" || ((kind === "bond" || kind === "vlan") && own.kind === "bridge"))).map(({ name }) => name);
}
/** What Linux and Proxmox take. */
export function interfaceNameFlaw(name: string, { interfaces }: HostNetwork): string | undefined {
  if (!name) return undefined;
  if (interfaces.some(other => other.name === name)) return "Ce nom est déjà pris";
  if (name.length > 15) return "Quinze caractères au plus";
  if (name.length === 1) return "Deux caractères au moins";
  return /^[a-z]\w+([:.]\d+)?$/i.test(name) ? undefined : "Lettres et chiffres, en commençant par une lettre";
}
