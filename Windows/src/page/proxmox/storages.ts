import * as v from "valibot";
import type { Parameters } from "../../bridge.ts";
import { Unread, type Link } from "../servers/link.ts";
import { taskIn } from "./calls.ts";
import type { Storage } from "./cluster.ts";
import { flag, number, text } from "./loose.ts";
import { keepsAll, readRetention, type Retention, writeRetention } from "./retention.ts";

/** A storage as it is set up for the whole cluster: where it really is, and what may be put on it. */
export type Definition = {
  /** `local-lvm` */
  id: string;
  /** `dir`, `nfs`, `zfspool`… */
  kind: string;
  isOn: boolean;
  /** By the names of Proxmox: `images`, `rootdir`, `backup`, `iso`, `vztmpl`, `snippets`, `import`. */
  contents: string[];
  /** The hosts that see it. Empty: all of them. */
  nodes: string[];
  /** The same on every host, by itself. Proxmox shares nothing. */
  isShared: boolean;
  /** Nothing: every backup is kept. */
  retention: Retention | undefined;
  /** What is particular to its kind: `path`, `server`, `export`… */
  options: Record<string, string>;
  digest?: string | undefined;
};
/** Those that cannot change once the storage is there: it would be another one. */
export const fixedOptions: ReadonlySet<string> = new Set(["path", "server", "export", "share", "vgname", "thinpool", "base", "portal", "target", "datastore", "pool", "fs-name"]);

const loose = v.pipe(v.union([v.string(), v.number(), v.boolean()]), v.transform(value => (typeof value === "boolean" ? (value ? "1" : "0") : String(value))));
const Entry = v.objectWithRest({ storage: text, type: text, disable: v.nullish(flag, false), content: v.nullish(text, ""), nodes: v.nullish(text, ""), shared: v.nullish(flag, false), "prune-backups": v.nullish(text), digest: v.nullish(text) }, v.nullish(loose));
const listed = (words: string) => words.split(",").filter(word => word && word !== "none").sort();

export const readingDefinitions = (link: Link): Promise<Definition[]> =>
  link.get(["storage"], answer => v.parse(v.array(Entry), answer).map(({ storage, type, disable, content, nodes, shared, "prune-backups": kept, digest, ...options }): Definition => {
    const retention = readRetention(kept ?? undefined);
    return { id: storage, kind: type, isOn: !disable, contents: listed(content), nodes: listed(nodes), isShared: shared, retention: keepsAll(retention) ? undefined : retention, digest: digest ?? undefined, options: Object.fromEntries(Object.entries(options).flatMap(([name, value]) => (value == null ? [] : [[name, value]]))) };
  }).sort((a, b) => a.id.localeCompare(b.id, "fr", { numeric: true })));

/** All that can change, spelled for Proxmox. */
const settingsOf = ({ options, contents, nodes, isOn, isShared, retention }: Definition): Parameters => ({
  ...Object.fromEntries(Object.entries(options).filter(([, value]) => value)), content: contents.length ? contents.toSorted().join(",") : "none",
  ...(nodes.length ? { nodes: nodes.toSorted().join(",") } : {}), ...(isOn ? {} : { disable: "1" }), ...(isShared ? { shared: "1" } : {}), ...(retention ? { "prune-backups": writeRetention(retention) } : {}),
});
const secret = (password: string): Parameters => (password ? { password } : {});

/** Proxmox tries it first, on the host that answers. @param password of a share or of a backup server: Proxmox keeps it for itself */
export const addStorage = async (link: Link, storage: Definition, password: string): Promise<void> => void (await link.send("POST", ["storage"], { storage: storage.id, type: storage.kind, ...settingsOf(storage), ...secret(password) }));
/** Only sends what differs. A password that is not given stays as it is. */
export async function changeStorage(link: Link, old: Definition, wanted: Definition, password = ""): Promise<void> {
  const before = settingsOf(old), after = settingsOf(wanted), gone = Object.keys(before).filter(name => after[name] === undefined && !fixedOptions.has(name));
  const change = { ...Object.fromEntries(Object.entries(after).filter(([name, value]) => before[name] !== value && !fixedOptions.has(name))), ...(gone.length ? { delete: gone.join(",") } : {}), ...secret(password) };
  if (Object.keys(change).length) await link.send("PUT", ["storage", old.id], { ...change, ...(old.digest ? { digest: old.digest } : {}) });
}
/** Proxmox forgets it. Nothing that is on it is deleted. */
export const removeStorage = async (link: Link, id: string): Promise<void> => void (await link.send("DELETE", ["storage", id]));

const answers: Record<string, string> = { nfs: "path", cifs: "share", pbs: "store", iscsi: "target", lvm: "vg", lvmthin: "lv", zfspool: "pool" };
/** What a host finds that a storage of this kind could be: the shares of a server, its own volume groups. @param query what it takes to ask: `server`, `username`, `password`, `portal`, `vg`… */
export const candidatesFor = async (link: Link, node: string, kind: string, query: Parameters): Promise<string[]> => {
  const name = answers[kind];
  return name ? link.get(["nodes", node, "scan", kind === "zfspool" ? "zfs" : kind], answer => v.parse(v.array(v.record(v.string(), v.unknown())), answer).flatMap(entry => (typeof entry[name] === "string" ? [entry[name]] : [])), query) : [];
};

/** A backup, and what becomes of it when only some are kept. `renamed`: its name does not say what it is, and Proxmox leaves it alone. */
export type Verdict = { volume: string; machine: number | undefined; createdAt: number | undefined; fate: "keep" | "remove" | "protected" | "renamed" };
const pruningOf = ({ node, name }: Storage) => ["nodes", node, "storage", name, "prunebackups"];
/** What would go, without touching anything. */
export const pruningBy = (link: Link, storage: Storage, retention: Retention): Promise<Verdict[]> =>
  link.get(pruningOf(storage), answer => v.parse(v.array(v.object({ volid: text, vmid: v.nullish(number), ctime: v.nullish(number), mark: v.fallback(v.picklist(["keep", "remove", "protected", "renamed"]), "renamed") })), answer).map(({ volid, vmid, ctime, mark }) => ({ volume: volid, machine: vmid ?? undefined, createdAt: ctime ?? undefined, fate: mark })), { "prune-backups": writeRetention(retention) });
/** Deletes for good those that are not kept. @returns the task that does it */
export const prune = async (link: Link, storage: Storage, retention: Retention): Promise<string> => taskIn(await link.send("DELETE", pruningOf(storage), { "prune-backups": writeRetention(retention) }));

/** A system ready to be unpacked in a container, as the catalogue of Proxmox lists it. @property id the name of its file, `debian-13-standard_13.6-1_amd64.tar.zst` @property words what the catalogue says of it */
export type Template = { id: string; words: string };
/** The catalogue as the server fetched it last night, sorted by name. */
export const readingTemplates = (link: Link, node: string): Promise<Template[]> =>
  link.get(["nodes", node, "aplinfo"], answer => v.parse(v.array(v.object({ template: text, headline: v.nullish(text, ""), description: v.nullish(text, "") })), answer).map(({ template, headline, description }) => ({ id: template, words: `${headline} ${description}` })).sort((a, b) => a.id.localeCompare(b.id, "fr", { numeric: true })));

/** An installer on the web, as the server sees it from where it is. @property name what it will be called on the server @property size nothing when the other end does not say @property compression `bz2`: it is not compressed any more once it is there */
export type RemoteFile = { address: string; name: string; size: number | undefined; compression: string | undefined };
/** How Proxmox names a file: without folders, and with nothing but plain characters. */
export const storedName = (name: string): string => name.replace(/.*[/\\]/s, "").replace(/[^A-Za-z0-9_.-]/g, "_");
/** @param name as it is over there */
export function remoteFile(address: string, name: string, size?: number): RemoteFile {
  const packed = name.match(/^(.+)\.(gz|bz2|zst|lzo)$/i);
  return { address, name: storedName(packed?.[1] ?? name), size, compression: packed?.[2]?.toLowerCase() };
}
/** Proxmox fetches nothing else as an installer. */
export const isInstaller = ({ name }: Pick<RemoteFile, "name">): boolean => /.+\.(iso|img)$/i.test(name);
/** Asks the other end about a file, without fetching it. */
export const askRemote = (link: Link, node: string, address: string): Promise<RemoteFile> =>
  link.get(["nodes", node, "query-url-metadata"], answer => {
    const { filename, size } = v.parse(v.object({ filename: v.nullish(text), size: v.nullish(number) }), answer);
    // Without a name, it is a page, or an address that ends with a slash.
    return remoteFile(address, filename ?? new URL(address).pathname.split("/").at(-1) ?? "", size ?? undefined);
  }, { url: address });

/** A system the server fetches itself, for a machine to be made of it. */
export type Download = { is: "template"; file: string } | { is: "installer"; file: RemoteFile };
/** What it will be called once it is there. An installer of that name must not be there already: Proxmox writes over nothing. */
export const volumeOf = (download: Download, storage: Pick<Storage, "name">): string => (download.is === "template" ? `${storage.name}:vztmpl/${download.file}` : `${storage.name}:iso/${download.file.name}`);
/** @returns the task that fetches it */
export const fetchSystem = async (link: Link, download: Download, { node, name }: Pick<Storage, "node" | "name">): Promise<string> =>
  taskIn(download.is === "template" ? await link.send("POST", ["nodes", node, "aplinfo"], { storage: name, template: download.file })
    : await link.send("POST", ["nodes", node, "storage", name, "download-url"], { content: "iso", filename: download.file.name, url: download.file.address, ...(download.file.compression ? { compression: download.file.compression } : {}) }));

/** What Proxmox takes a file for, by its name. Nothing for what it would refuse. */
export const contentOfFile = (name: string): "iso" | "vztmpl" | "import" | undefined => (/.+\.(iso|img)$/i.test(name) ? "iso" : /.+\.tar\.(gz|xz|zst)$/i.test(name) ? "vztmpl" : /.+\.(ova|qcow2|raw|vmdk)$/i.test(name) ? "import" : undefined);
/** An accent goes, and leaves its letter. */
export const sentName = (name: string): string => storedName(name.normalize("NFD").replace(/\p{M}/gu, ""));
/** Puts a file of this computer on a storage, over one of the same name. @param tell from 0 to 1 @returns the task that puts it in its place */
export async function sendFile(link: Link, file: File, { node, name }: Storage, tell: (share: number) => void, stop: AbortSignal): Promise<string> {
  const content = contentOfFile(file.name);
  if (!content) throw new Unread({ kind: "rejected", message: "Proxmox ne prend que les fichiers .iso, .img, .tar.gz, .tar.xz, .tar.zst, .ova, .qcow2, .raw et .vmdk" });
  return taskIn(await link.upload(["nodes", node, "storage", name, "upload"], { content }, file, sentName(file.name), tell, stop));
}
