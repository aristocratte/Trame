import { number } from "../../design/format.ts";
import type { Machine } from "../../proxmox/cluster.ts";
import { type Card, cardSettings, cardsOf } from "../../proxmox/configuration/cards.ts";
import type { Configuration } from "../../proxmox/configuration/configuration.ts";
import { settings } from "../../proxmox/configuration/settings.ts";
import { Part } from "./part.ts";

type Kind = Machine["kind"];

/** The cards a virtual machine can believe it has, the usual ones first. */
export const cardModels = ([
  ["virtio", "VirtIO"], ["e1000", "Intel E1000"], ["e1000e", "Intel E1000E"], ["rtl8139", "Realtek RTL8139"], ["vmxnet3", "VMware vmxnet3"], ["e1000-82540em", "Intel 82540EM"], ["e1000-82544gc", "Intel 82544GC"], ["e1000-82545em", "Intel 82545EM"],
  ["i82551", "Intel 82551"], ["i82557b", "Intel 82557B"], ["i82559er", "Intel 82559ER"], ["pcnet", "AMD PCnet"], ["ne2k_pci", "NE2000 PCI"], ["ne2k_isa", "NE2000 ISA"],
] as const).map(([value, title]) => ({ value, title }));

/** A network card in the words of whoever uses the machine: its slot, what it is plugged into, and what is set in an unusual way. */
export function cardFacts(card: Card, kind: Kind, configuration: Configuration): { title: string; facts: string[] } {
  const { slot, vlan } = card, trunks = configuration.get(cardSettings.trunks(slot)), rate = configuration.get(cardSettings.rate(slot)), mtu = configuration.get(cardSettings.mtu(slot)), queues = configuration.get(cardSettings.queues(slot)) ?? 1;
  return {
    title: kind === "container" ? card.name : `Carte ${cardModels.find(({ value }) => value === card.name)?.title ?? card.name}`,
    facts: [
      slot, card.bridge || "Aucun pont", card.isUnplugged && "Câble débranché", vlan !== null && `VLAN ${vlan}`, trunks && `VLAN admis ${trunks.replaceAll(";", ", ")}`, rate !== null && `${number(rate)}\u00A0Mo/s au plus`,
      mtu !== null && (mtu === 1 ? "MTU du pont" : `MTU ${mtu}`), queues > 1 && `${queues} files`,
    ].filter(fact => typeof fact === "string" && fact !== "") as string[],
  };
}

/** What was asked for, and what the network gave when that is known. @param found the addresses the machine answers to, when it has no other card */
export function addressWords({ slot }: Card, kind: Kind, configuration: Configuration, [found]: string[]): { main: string; note?: string | undefined } | undefined {
  const four = configuration.get(cardSettings.address(slot, kind)), six = configuration.get(cardSettings.address6(slot, kind)), gateway = configuration.get(cardSettings.gateway(slot, kind));
  const sixth = six === "" || six === "manual" ? undefined : six === "dhcp" ? "IPv6 par DHCP" : six === "auto" ? "IPv6 par SLAAC" : six;
  if (four === "" || four === "manual") return found || sixth ? { main: found ?? sixth!, note: found && sixth } : undefined;
  if (four === "dhcp") return { main: found ?? "DHCP", note: [found && "DHCP", sixth].filter(Boolean).join(", ") || undefined };
  return { main: four, note: sixth ?? (gateway ? `Passerelle ${gateway}` : "Fixe") };
}

/** A card like those that are there already, protected by the firewall as Proxmox suggests. @param bridges by name */
export function newCard(kind: Kind, configuration: Configuration, bridges: string[]): Part {
  const cards = cardsOf(configuration, kind), slot = configuration.freeSlot("net", 32) ?? "net0", bridge = cards[0]?.bridge || bridges[0] || "vmbr0", names = new Set(cards.map(({ name }) => name));
  if (kind === "container") return Part.of(slot, `name=${Array.from({ length: 33 }, (_, rank) => `eth${rank}`).find(name => !names.has(name))},bridge=${bridge},firewall=1,ip=dhcp`);
  // That of the cards already there. Without any, one that the system inside knows without a driver.
  return Part.of(slot, `${cards[0]?.name ?? (configuration.get(settings.system).startsWith("l2") ? "virtio" : "e1000")},bridge=${bridge},firewall=1`);
}

/** The name of a card inside a container. Linux has room for fifteen characters. */
export function cardNameFlaw(name: string, others: string[]): string | undefined {
  if (!name) return "La carte a besoin d’un nom, comme eth0";
  if (!/^[\w.-]+$/.test(name)) return "Des lettres sans accent, des chiffres, - _ et .";
  return name.length > 15 ? "Quinze caractères au plus" : others.includes(name) ? `Une autre carte s’appelle déjà ${name}` : undefined;
}

const digitsIn = (address: string) => address.toUpperCase().replace(/[:\-. ]/g, "");
/** `BC:24:11:6D:21:59`, however it is typed. */
export function hardwareAddressFlaw(address: string): string | undefined {
  const digits = digitsIn(address);
  if (!digits) return undefined;
  if (!/^[\dA-F]+$/.test(digits)) return "Des chiffres et des lettres de A à F";
  // Otherwise it stands for a group of cards, and Proxmox turns it down.
  if (digits.length > 1 && Number.parseInt(digits[1]!, 16) % 2) return "Le deuxième caractère doit être 0, 2, 4, 6, 8, A, C ou E";
  return digits.length === 12 ? undefined : "Douze caractères, comme BC:24:11:6D:21:59";
}
/** As Proxmox writes it. */
export const tidyHardwareAddress = (address: string): string => digitsIn(address).match(/../g)?.join(":") ?? "";

const partsOf = (text: string) => text.split(/[ ,;]+/).filter(Boolean);
/** The VLANs a card lets through: `10;20;100-110`. Only a virtual machine takes ranges. */
export function vlansFlaw(text: string, kind: Kind): string | undefined {
  for (const part of partsOf(text)) {
    const [, first, last] = part.match(/^(\d+)(?:-(\d+))?$/) ?? [];
    if (!first) return kind === "container" ? "Des numéros séparés par des points-virgules" : "Des numéros ou des plages, comme 10;20;100-110";
    if (last && kind === "container") return "Un conteneur ne prend pas de plage";
    if ([first, last ?? first].some(number => Number(number) < 1 || Number(number) > 4094)) return "De 1 à 4094";
    if (last && Number(first) >= Number(last)) return `La plage ${part} est à l’envers`;
  }
  return undefined;
}
export const tidyVLANs = (text: string): string => partsOf(text).join(";");
