import { Box, Disc, type LucideIcon } from "lucide-react";
import { amount } from "../../design/format.ts";
import { type Reading, reading, valueOf } from "../../machines/file.ts";
import { volumesOn } from "../../proxmox/calls.ts";
import { type Machine, roomiest, type Storage } from "../../proxmox/cluster.ts";
import { readingOffer } from "../../proxmox/offer.ts";
import { type Download, readingTemplates, type RemoteFile, type Template, volumeOf } from "../../proxmox/storages.ts";
import { fileName, type Volume } from "../../proxmox/volumes.ts";
import type { Link } from "../../servers/link.ts";
import { uses } from "./applications.ts";
import { rankOf, usualSystems } from "./distributions.ts";
import { byAge, type System, systemIn, versionOf } from "./known.ts";

/** What a new machine starts from: a template for a container, an installer for a virtual machine. `download`: the server has to fetch it first. */
export type Source = { is: "stored"; volume: string } | { is: "download"; download: Download; storage: Storage };
/** Where it is, or will be: `local:iso/debian-13.6.0-amd64-netinst.iso` */
export const placeOf = (source: Source): string => (source.is === "stored" ? source.volume : volumeOf(source.download, source.storage));

/** Something a machine can start from, on a storage already or not. @property id where it is, or will be: the same file is the same offer once it has been fetched @property size in bytes, nothing when nobody knows before it is there: the catalogue does not say @property words what else the catalogue says of it, `Trixie`, to find it by */
export type Offer = { id: string; source: Source; system: System; size: number | undefined; addedAt: number | undefined; words: string };
export const offerOf = (source: Source, more: Partial<Offer> = {}): Offer => {
  const id = placeOf(source);
  return { id, source, system: systemIn(fileName(id)), size: source.is === "download" && source.download.is === "installer" ? source.download.file.size : undefined, addedAt: undefined, words: "", ...more };
};
const stored = ({ id, size, createdAt }: Volume, words = "") => offerOf({ is: "stored", volume: id }, { size, addedAt: createdAt, words });
export const offerOfInstaller = (file: RemoteFile, storage: Storage): Offer => offerOf({ is: "download", download: { is: "installer", file }, storage });
export const isStored = ({ source }: Offer): boolean => source.is === "stored";
/** For a system that has no version to show. */
export const offerIcon = ({ id, system }: Offer): LucideIcon => (system.application ? uses[system.application.use].icon : id.includes(":iso/") ? Disc : Box);
/** `À télécharger, 662 Mo`, and the file itself. */
export const explanationOf = (offer: Offer): string => [[!isStored(offer) && "À télécharger", offer.size !== undefined && amount(offer.size)].filter(Boolean).join(", "), fileName(offer.id)].filter(Boolean).join("\n");

/** The newest of each system first, the best known ahead, then the ones before. */
const arranged = (offers: Offer[]): Offer[] =>
  [...Map.groupBy(offers, ({ system }) => system.name)].flatMap(([name, offers]) => offers.sort((a, b) => byAge(b.system, a.system)).map((offer, age) => ({ offer, age, rank: rankOf(name) })))
    .sort((a, b) => a.age - b.age || a.rank - b.rank || (a.offer.id < b.offer.id ? -1 : 1)).map(({ offer }) => offer);
/** Of a plain system, by its name. */
const newest = (offers: Offer[], name: string): Offer | undefined => offers.filter(({ system }) => system.name === name && !system.application).sort((a, b) => byAge(b.system, a.system))[0];

/** The systems there are for one kind of machine. @property stored on the storages of the host @property fetchable in the catalogue, and not on the storages */
export type Shelf = { stored: Offer[]; fetchable: Offer[] };
export const allOf = ({ stored, fetchable }: Shelf): Offer[] => [...stored, ...fetchable];
/** What a machine starts from unless told otherwise: Debian, or the last system that was added. */
export const usualOf = ({ stored, fetchable }: Shelf): Offer | undefined => newest(stored, "Debian") ?? stored.filter(({ system }) => !system.application).sort((a, b) => (b.addedAt ?? 0) - (a.addedAt ?? 0))[0] ?? newest(fetchable, "Debian");
/** The few to choose from at a glance: those the host has, then the usual ones it can fetch. @param guests the first of these that is not among them takes the last place */
export function shownOf(shelf: Shelf, places: number, guests: Offer[]): Offer[] {
  const all = allOf(shelf);
  // Older ones are for the catalogue: nobody without Debian 11 misses it.
  const missing = usualSystems.flatMap(name => newest(all, name) ?? []).filter(offer => !shelf.stored.some(({ system }) => system.name === offer.system.name && versionOf(system) === versionOf(offer.system)));
  const shown = [...shelf.stored, ...missing].slice(0, places), guest = guests.find(({ id }) => !shown.some(offer => offer.id === id));
  return guest ? [...shown.slice(0, places - 1), all.find(({ id }) => id === guest.id) ?? guest] : shown;
}

/** `virtio-win-0.1.285.iso`: what Windows needs to see a disk on VirtIO, and nothing to start from. */
const isDrivers = ({ id, content }: Volume) => content === "iso" && fileName(id).toLowerCase().startsWith("virtio-win");

/** What a host has to make machines of, and what it could fetch. */
export type Stock = {
  host: string;
  shelves: Record<Machine["kind"], Shelf>;
  /** The disc that lets Windows use VirtIO. */
  drivers: string | undefined;
  /** The first one of the host. Nothing when it has none, or when nobody knows. */
  bridge: string | undefined;
  /** Why nothing can be fetched for a container. Nothing when something can. */
  obstacle: string | undefined;
  /** The storages that did not answer, and why. */
  silences: Record<string, string>;
  /** Everybody has answered. */
  isWhole: boolean;
};
export function stockOf(host: string, { files, catalogue, storages, bridge, silences = {}, isWhole = true }: { files: Volume[]; catalogue: Reading<Template[]>; storages: Storage[]; bridge?: string | undefined; silences?: Record<string, string>; isWhole?: boolean }): Stock {
  const shelf = roomiest(storages.filter(({ accepts, name }) => accepts.includes("vztmpl") && !(name in silences))), templates = files.filter(({ content }) => content === "vztmpl"), entries = valueOf(catalogue) ?? [], words = new Map(entries.map(({ id, words }) => [id, words])), names = new Set(templates.map(({ id }) => fileName(id)));
  return {
    host, bridge, silences, isWhole,
    shelves: {
      virtualMachine: { stored: arranged(files.filter(file => file.content === "iso" && !isDrivers(file)).map(file => stored(file))), fetchable: [] },
      container: { stored: arranged(templates.map(file => stored(file, words.get(fileName(file.id))))), fetchable: shelf ? arranged(entries.filter(({ id }) => !names.has(id)).map(({ id, words }) => offerOf({ is: "download", download: { is: "template", file: id }, storage: shelf }, { words }))) : [] },
    },
    drivers: files.filter(isDrivers).map(({ id }) => id).sort((a, b) => fileName(b).localeCompare(fileName(a), "en", { numeric: true }))[0],
    obstacle: !shelf ? "Aucun stockage n’accepte de modèles de conteneur" : !catalogue ? "Le catalogue du serveur se fait attendre" : "failure" in catalogue ? catalogue.failure : !entries.length ? "Le catalogue du serveur est vide\u00A0: Proxmox le remplit chaque nuit" : undefined,
  };
}
/**
 * Asks for everything at once.
 * @param publish gets the whole once everybody has answered, or what there is after two seconds, and again each time somebody slower answers
 */
export async function readStock(link: Link, host: string, storages: Storage[], bridge: string | undefined, publish: (stock: Stock) => void, stop: AbortSignal): Promise<void> {
  const files = new Map<string, Volume[]>(), silences: Record<string, string> = {};
  let catalogue: Reading<Template[]>, first = bridge, awaited = storages.length + 2, isOverdue = false;
  const say = () => !stop.aborted && (awaited === 0 || isOverdue) && publish(stockOf(host, { files: [...files.values()].flat(), catalogue, storages, bridge: first, silences: { ...silences }, isWhole: awaited === 0 }));
  const heard = <Value>(ask: () => Promise<Value>, learn: (answer: Reading<Value>) => void) => reading(ask).then(answer => { learn(answer); awaited -= 1; say(); });
  const patience = setTimeout(() => { isOverdue = true; say(); }, 2_000);
  await Promise.all([
    ...storages.map(storage => heard(() => volumesOn(link, storage), answer => { if (answer && "value" in answer) files.set(storage.id, answer.value); else silences[storage.name] = answer?.failure ?? ""; })),
    heard(() => readingTemplates(link, host), answer => (catalogue = answer)),
    heard(async () => bridge ?? (await readingOffer(link, host)).bridges[0]?.name, answer => (first = valueOf(answer))),
  ]);
  clearTimeout(patience);
}
