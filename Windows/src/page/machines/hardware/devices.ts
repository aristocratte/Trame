import { amount, number } from "../../design/format.ts";
import type { Machine } from "../../proxmox/cluster.ts";
import type { Configuration } from "../../proxmox/configuration/configuration.ts";
import { device, settings, virtual } from "../../proxmox/configuration/settings.ts";
import type { HostOffer } from "../../proxmox/offer.ts";
import { type DeviceKind, deviceKinds, devicesFor } from "./entries.ts";
import type { Part } from "./part.ts";

/** One of them, in the slot it has: `usb0`. */
export type Device = { kind: DeviceKind; slot: string };

/** Those a machine uses of one kind, in order. The watchdog is the only one without a number. */
const slotsOf = (kind: DeviceKind, configuration: Configuration) => (kind === "watchdog" ? ["watchdog"].filter(slot => configuration.options[slot] !== undefined) : configuration.slots(deviceKinds[kind].family));
export const devicesIn = (configuration: Configuration, kind: Machine["kind"]): Device[] => devicesFor(kind).flatMap(kind => slotsOf(kind, configuration).map(slot => ({ kind, slot })));

/** The first slot nothing uses, when there is one left. */
export function freeDeviceSlot(kind: DeviceKind, configuration: Configuration): string | undefined {
  if (kind === "watchdog") return configuration.options.watchdog === undefined ? "watchdog" : undefined;
  // Systems of the last fifteen years all find USB devices behind one controller.
  const count = { usb: ["l26", "win8", "win10", "win11"].includes(configuration.get(settings.system)) ? 15 : 5, pci: 16, serial: 4, parallel: 3, sound: 1, random: 1, folder: 10, node: 256 }[kind];
  return configuration.freeSlot(deviceKinds[kind].family, count);
}
/** Set up as Proxmox suggests. */
export const usualDevice: Partial<Record<DeviceKind, string>> = { serial: "socket", sound: "device=ich9-intel-hda,driver=spice", random: "/dev/urandom,max_bytes=1024,period=1000", watchdog: "model=i6300esb,action=reset" };

export const soundCards = [{ value: "ich9-intel-hda", title: "Intel HDA (ICH9)" }, { value: "intel-hda", title: "Intel HDA (ICH6)" }, { value: "AC97", title: "AC’97" }];
/** What happens to a machine that has stopped answering. */
export const watchdogActions = [{ value: "reset", title: "Redémarrer" }, { value: "shutdown", title: "Éteindre proprement" }, { value: "poweroff", title: "Couper le courant" }, { value: "pause", title: "Mettre en pause" }, { value: "debug", title: "Le noter seulement" }, { value: "none", title: "Ne rien faire" }];

/** Which device of the server a machine is given: one of this server, by what it is or where it is plugged in; a name given to it for the whole cluster; or whatever is plugged into the computer that shows the screen, for USB only. Both words are kept while another mode is tried. */
export type Source = { mode: "server" | "mapping" | "spice"; identifier: string; mapping: string };
const hostSetting = (slot: string) => (slot.startsWith("usb") ? device.usb(slot) : device.pci(slot));
export function sourceIn(part: Pick<Part, "get">): Source {
  const identifier = part.get(hostSetting), mapping = part.get(device.mapping);
  return identifier.toLowerCase() === "spice" ? { mode: "spice", identifier: "", mapping } : { mode: mapping ? "mapping" : "server", identifier, mapping };
}
export const withSource = (part: Part, { mode, identifier, mapping }: Source): Part => part.with(hostSetting, mode === "server" ? identifier : mode === "spice" ? "spice" : "").with(device.mapping, mode === "mapping" ? mapping : "");

/** The name of something shared by a whole cluster. */
export const mappingFlaw = (name: string): string | undefined => (!name || /^[a-z][\w-]+$/i.test(name) ? undefined : "Une lettre, puis des lettres, des chiffres, - et _");
export function sourceFlaw({ mode, identifier, mapping }: Source, kind: "usb" | "pci"): string | undefined {
  if (mode === "spice") return undefined;
  if (mode === "mapping") return mappingFlaw(mapping);
  if (!identifier) return undefined;
  // `046d:c52b` for a device wherever it is plugged in, `1-1.2` for whatever is in a port.
  if (kind === "usb") return /^((0x)?[\da-f]{4}:(0x)?[\da-f]{4}|\d+-\d+(\.\d+)*)$/i.test(identifier) ? undefined : "Un identifiant comme 046d:c52b, ou un port comme 1-1.2";
  // `0000:01:00.0`, or `0000:01:00` for all the functions of a card. Several are separated by `;`.
  return identifier.split(";").every(address => /^([\da-f]{4}:)?[\da-f]{2}:[\da-f]{2}(\.[0-7])?$/i.test(address)) ? undefined : "Une adresse comme 0000:01:00.0";
}
export const isSourceReady = (source: Source, kind: "usb" | "pci"): boolean => source.mode === "spice" || (!!(source.mode === "server" ? source.identifier : source.mapping) && !sourceFlaw(source, kind));
/** `0000:01:00` in `0000:01:00.0` */
export const withoutFunction = (address: string): string => address.split(".")[0]!;
export const hasAllFunctions = (address: string): boolean => !!address && !address.includes(".");

/** A device in the words of whoever uses the machine: its slot, which one it is, and how it is set. */
export function deviceWords({ kind, slot }: Device, configuration: Configuration, offer: HostOffer | undefined): { title: string; facts: string[] } {
  const get = <Value>(setting: (slot: string) => Parameters<typeof configuration.get<Value>>[0]) => configuration.get(setting(slot)), { title } = deviceKinds[kind];
  const said = (title: string, ...facts: (string | false | undefined)[]) => ({ title, facts: [slot, ...facts.filter((fact): fact is string => !!fact)] });
  switch (kind) {
    case "usb": case "pci": {
      const { mode, identifier, mapping } = sourceIn({ get }), devices = [...(offer?.usbDevices ?? []), ...(offer?.pciDevices ?? [])];
      // A card given with all its functions goes by the name of the first.
      const name = mode === "mapping" ? mapping : mode === "spice" ? "USB par SPICE" : (devices.find(({ id }) => id === identifier || id === `${identifier}.0`)?.name ?? title);
      const where = mode === "mapping" ? "Correspondance du cluster" : mode === "spice" ? "Branché sur l’ordinateur qui affiche l’écran" : identifier;
      return kind === "usb"
        ? said(name, where, get(device.isUSB3) && "USB 3")
        : said(name, where, mode === "server" && hasAllFunctions(identifier) && "Toutes ses fonctions", get(device.isPCIExpress) && "PCI Express", get(device.isMainGraphics) && "Écran principal", !get(device.exposesFirmware) && "Sans ROM", get(device.mediated));
    }
    case "serial": {
      const port = get(device.serialPort);
      return said(title, port === "socket" ? "Console du serveur" : port, configuration.get(virtual.display) === slot && "Sert d’écran");
    }
    case "parallel": return said(title, configuration.options[slot]);
    case "sound": return said(title, soundCards.find(({ value }) => value === configuration.get(device.soundCard))?.title, configuration.get(device.soundOutput) === "none" ? "Sans sortie" : "Sortie SPICE");
    case "random": {
      const bytes = configuration.get(device.randomBytes);
      return said(title, configuration.get(device.randomSource), bytes !== null && (bytes === 0 ? "Sans limite" : `${amount(bytes)} toutes les ${number(configuration.get(device.randomPeriod) ?? 1000)}\u00A0ms`));
    }
    // Without an action, the machine starts again.
    case "watchdog": return said(title, configuration.get(device.watchdogModel), watchdogActions.find(({ value }) => value === (configuration.get(device.watchdogAction) || "reset"))?.title);
    case "folder": {
      const cache = get(device.sharedFolderCache), lists = get(device.exposesAccessLists);
      return said(get(device.sharedFolder), "Dossier du serveur", cache !== "auto" && `Cache ${cache}`, get(device.bypassesCache) && "Accès direct", lists && "ACL", get(device.exposesAttributes) && !lists && "Attributs étendus");
    }
    case "node": {
      const user = get(device.user), group = get(device.group);
      return said(get(device.path), user !== null && `uid ${user}`, group !== null && `gid ${group}`, get(device.mode), get(device.deniesWriting) && "Lecture seule");
    }
  }
}

/** Who can do what with a device inside a container: `0660`. Each is a sum, 4 to read and 2 to write. */
export const readMode = (text: string): [owner: number, group: number, others: number] => (/^0[0-7]{3}$/.test(text) ? [Number(text[1]), Number(text[2]), Number(text[3])] : [6, 6, 0]);
/** Nothing for the usual one. */
export const writeMode = (rights: [number, number, number]): string => (rights.join("") === "660" ? "" : `0${rights.join("")}`);
export const rightWords = [{ value: "0", title: "Aucun droit" }, { value: "4", title: "Lire" }, { value: "2", title: "Écrire" }, { value: "6", title: "Lire et écrire" }];
