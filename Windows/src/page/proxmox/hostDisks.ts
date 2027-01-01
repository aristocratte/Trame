import * as v from "valibot";
import type { Parameters } from "../../bridge.ts";
import { attempt, type Link } from "../servers/link.ts";
import { taskIn } from "./calls.ts";
import type { Usage } from "./cluster.ts";
import { flag, number, text } from "./loose.ts";

export type Health = "good" | /** It says itself that it is about to fail. */ "failing" | /** It does not say, like most disks behind a controller or in a virtual machine. */ "unknown";
/** @property use `LVM`, `ZFS`, `ext4` */
export type Partition = { path: string; size: number; use: string | undefined; isMounted: boolean };
/** A disk that is really in a host. */
export type HostDisk = {
  /** `/dev/nvme0n1` */
  path: string;
  model: string;
  kind: "nvme" | "ssd" | "hdd" | "usb" | "unknown";
  size: number;
  health: Health;
  /** What is left of the life of an SSD, 0 to 1. Nothing for a disk that does not say. */
  life: number | undefined;
  /** What takes it as a whole. Nothing for one that nothing uses, or that is cut in partitions. */
  use: string | undefined;
  isMounted: boolean;
  hasPartitionTable: boolean;
  partitions: Partition[];
};
/** Nothing is on it: something can be made of it. */
export const isFreeDisk = ({ use, partitions, isMounted }: HostDisk): boolean => !use && !partitions.length && !isMounted;
const healthIn = (said: string | null | undefined): Health => (said === "PASSED" || said === "OK" ? "good" : said?.startsWith("FAIL") ? "failing" : "unknown");

const Entries = v.array(v.object({
  devpath: text, parent: v.nullish(text), model: v.nullish(text, ""), type: v.nullish(text, ""), size: v.nullish(number, 0), health: v.nullish(text), used: v.nullish(text), mounted: v.nullish(flag, false), gpt: v.nullish(flag, false),
  // `N/A` for one that does not say.
  wearout: v.fallback(v.nullish(number), null),
}));
const disks = (node: string, ...rest: string[]) => ["nodes", node, "disks", ...rest];
/** Asks each disk how it is: one that sleeps takes a few seconds. */
export const readingDisks = (link: Link, node: string): Promise<HostDisk[]> =>
  link.get(disks(node, "list"), answer => {
    const entries = v.parse(Entries, answer);
    return entries.filter(({ parent }) => !parent).map(({ devpath, model, type, size, health, used, mounted, gpt, wearout }): HostDisk => ({
      path: devpath, model, size, kind: (["nvme", "ssd", "hdd", "usb"] as const).find(kind => kind === type) ?? "unknown", health: healthIn(health), life: wearout == null ? undefined : wearout / 100,
      // Proxmox says that for a disk that is only cut in pieces.
      use: !used || used === "partitions" ? undefined : used, isMounted: mounted, hasPartitionTable: gpt,
      partitions: entries.filter(({ parent }) => parent === devpath).map(({ devpath, size, used, mounted }) => ({ path: devpath, size, use: used ?? undefined, isMounted: mounted })),
    })).sort((a, b) => a.path.localeCompare(b.path, "en", { numeric: true }));
  }, { "include-partitions": "1" });

/** What a disk says of itself, one fact after the other: `Reallocated_Sector_Ct`, `0`. @property isFailing it went under the threshold of its maker */
export type Fact = { name: string; value: string; isFailing: boolean };
export const readingReport = (link: Link, node: string, disk: string): Promise<Fact[]> =>
  link.get(disks(node, "smart"), answer => {
    const { attributes, text: said } = v.parse(v.object({ text: v.nullish(text, ""), attributes: v.nullish(v.array(v.object({ name: text, value: v.fallback(v.nullish(number, 0), 0), threshold: v.fallback(v.nullish(number, 0), 0), raw: v.nullish(text, "") })), []) }), answer);
    return [
      ...attributes.map(({ name, value, threshold, raw }) => ({ name, value: raw, isFailing: (threshold ?? 0) > 0 && (value ?? 0) <= (threshold ?? 0) })),
      // `Power On Hours:      12,345`: an NVMe disk.
      ...said.split("\n").flatMap(line => { const at = line.indexOf(":"), name = line.slice(0, at).trim(), value = line.slice(at + 1).trim(); return at > 0 && name && value ? [{ name, value, isFailing: false }] : []; }),
    ];
  }, { disk });
/** Everything that is on it is lost. */
export const wipeDisk = async (link: Link, node: string, path: string): Promise<string> => taskIn(await link.send("PUT", disks(node, "wipedisk"), { disk: path }));
/** Gives a free disk the table its partitions are written in. */
export const prepareDisk = async (link: Link, node: string, path: string): Promise<string> => taskIn(await link.send("POST", disks(node, "initgpt"), { disk: path }));

/** Something made of the disks of a host, that a storage can be put on. @property name `pve`, `data`, `tank`, `/mnt/pve/films` @property group of LVM-thin: the group of LVM it is in @property usage nothing for a folder: its storage says it @property members the disks and partitions under it, when Proxmox says which @property state of a ZFS pool: `ONLINE`, `DEGRADED`, `FAULTED` */
export type DiskPool = { name: string; kind: "lvm" | "lvmthin" | "zfs" | "directory"; group?: string; usage: Usage | undefined; members: string[]; state: string | undefined };

type Tree = { name?: string | null | undefined; children?: Tree[] | null | undefined };
const TreeEntry: v.GenericSchema<Tree> = v.object({ name: v.nullish(v.string()), children: v.nullish(v.array(v.lazy(() => TreeEntry))) });
/** The disks at the ends of the tree of a pool. */
const leavesOf = ({ name, children }: Tree): string[] => (children?.length ? children.flatMap(leavesOf) : name ? [name] : []);
export async function readingPoolsOfDisks(link: Link, node: string): Promise<DiskPool[]> {
  const [groups, thin, zfs, folders] = await Promise.all([
    link.get(disks(node, "lvm"), answer => v.parse(v.object({ children: v.nullish(v.array(v.object({ name: text, size: number, free: number, children: v.nullish(v.array(v.object({ name: text })), []) })), []) }), answer).children.map(({ name, size, free, children }): DiskPool => ({ name, kind: "lvm", usage: { used: size - free, total: size }, members: children.map(({ name }) => name), state: undefined }))),
    link.get(disks(node, "lvmthin"), answer => v.parse(v.array(v.object({ lv: text, vg: text, used: number, lv_size: number })), answer).map(({ lv, vg, used, lv_size }): DiskPool => ({ name: lv, kind: "lvmthin", group: vg, usage: { used, total: lv_size }, members: [], state: undefined }))),
    // A host without ZFS refuses to talk about it.
    attempt(() => link.get(disks(node, "zfs"), answer => v.parse(v.array(v.object({ name: text, alloc: number, size: number, health: v.nullish(text) })), answer))).then(answer => Promise.all(("value" in answer ? answer.value : []).map(async ({ name, alloc, size, health }): Promise<DiskPool> => {
      const details = await attempt(() => link.get(disks(node, "zfs", name), answer => leavesOf(v.parse(TreeEntry, answer))));
      return { name, kind: "zfs", usage: { used: alloc, total: size }, members: "value" in details ? details.value : [], state: health ?? undefined };
    }))),
    link.get(disks(node, "directory"), answer => v.parse(v.array(v.object({ path: text, device: text })), answer).map(({ path, device }): DiskPool => ({ name: path, kind: "directory", usage: undefined, members: [device], state: undefined }))),
  ]);
  return [...groups, ...thin, ...zfs, ...folders];
}

/** Under that many disks, ZFS refuses. */
export const fewestDisks = { single: 1, mirror: 2, raid10: 4, raidz: 3, raidz2: 4, raidz3: 5 } as const;
export type Redundancy = keyof typeof fewestDisks;
/** What to make of some free disks. @property disks several for ZFS, one otherwise @property fileSystem of a folder @property compression of ZFS: `on` lets it choose, which is LZ4 @property sectorSize of ZFS: 12 for sectors of 4 KiB, which nearly every disk has @property addsStorage machines can use it at once */
export type DiskPlan = { name: string; shape: DiskPool["kind"]; disks: string[]; redundancy: Redundancy; fileSystem: "ext4" | "xfs"; compression: string; sectorSize: number; addsStorage: boolean };
/** All that is on the disks is lost. */
export async function makePool(link: Link, node: string, plan: DiskPlan): Promise<string> {
  const [device = ""] = plan.disks, own: Parameters = plan.shape === "zfs" ? { devices: plan.disks.join(","), raidlevel: plan.redundancy, compression: plan.compression, ashift: String(plan.sectorSize) } : plan.shape === "directory" ? { device, filesystem: plan.fileSystem } : { device };
  return taskIn(await link.send("POST", disks(node, plan.shape), { name: plan.name, add_storage: plan.addsStorage ? "1" : "0", ...own }));
}
/** With all that is in it. Its storage goes too, and its disks can serve again. */
export const destroyPool = async (link: Link, node: string, { kind, name, group }: DiskPool): Promise<string> =>
  taskIn(await link.send("DELETE", disks(node, kind, kind === "directory" ? (name.split("/").at(-1) ?? name) : name), { "cleanup-config": "1", "cleanup-disks": "1", ...(group ? { "volume-group": group } : {}) }));
