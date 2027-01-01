import * as v from "valibot";
import { flag, number, share as shareOf, text } from "./loose.ts";

/** In bytes. */
export type Usage = { used: number; total: number };

export const share = ({ used, total }: Usage): number => (total > 0 ? Math.min(1, Math.max(0, used / total)) : 0);
export const free = ({ used, total }: Usage): number => Math.max(0, total - used);
/** Proxmox itself needs room to work, and a thin pool that fills up stops every machine on it. */
export const isTight = (usage: Usage): boolean => share(usage) >= 0.85;

/** A physical host. Without a load, it does not answer. */
export type Node = { id: string; load: NodeLoad | undefined };
export type NodeLoad = { processor: number; cores: number; memory: Usage; uptime: number };

export type Machine = {
  id: number;
  node: string;
  kind: "container" | "virtualMachine";
  name: string;
  state: { is: "running" | "paused"; load: MachineLoad } | { is: "stopped" | "template" | "unknown" };
  limits: { cores: number; memory: number; disk: number };
  tags: string[];
  /** What Proxmox is doing to it, and lets nobody else touch it meanwhile. */
  lock: string | undefined;
};
/** A virtual machine does not say how full its disks are. */
export type MachineLoad = { processor: number; memory: number; disk: number | undefined; uptime: number };

/** Without a usage, it is not there. */
export type Storage = {
  id: string;
  name: string;
  node: string;
  isShared: boolean;
  usage: Usage | undefined;
  /** `backup`, `images`, `rootdir`, `iso`, `vztmpl`, `snippets`, `import`. */
  accepts: string[];
  /** `dir`, `lvmthin`, `nfs`, `pbs`… */
  plugin: string;
};

/** Everything `/cluster/resources` says at one moment. */
export type Cluster = { nodes: Node[]; machines: Machine[]; storages: Storage[] };

export const loadOf = (machine: Machine): MachineLoad | undefined => ("load" in machine.state ? machine.state.load : undefined);

const NodeEntry = v.object({
  node: text, status: text, cpu: v.nullish(shareOf, 0), maxcpu: v.nullish(number, 0), mem: v.nullish(number, 0), maxmem: v.nullish(number, 0), uptime: v.nullish(number, 0),
});
const MachineEntry = v.object({
  type: v.picklist(["lxc", "qemu"]), vmid: number, node: text, name: v.nullish(text), status: v.nullish(text, "unknown"), template: v.nullish(flag, false), tags: v.nullish(text, ""), lock: v.nullish(text),
  cpu: v.nullish(shareOf, 0), mem: v.nullish(number, 0), disk: v.nullish(number, 0), uptime: v.nullish(number, 0), maxcpu: v.nullish(number, 0), maxmem: v.nullish(number, 0), maxdisk: v.nullish(number, 0),
});
const StorageEntry = v.object({ storage: text, node: text, status: text, shared: v.nullish(flag, false), disk: v.nullish(number, 0), maxdisk: v.nullish(number, 0), content: v.nullish(text, ""), plugintype: v.nullish(text, "") });
const Entries = v.array(v.looseObject({ type: text }));

const order = new Intl.Collator("fr", { numeric: true }).compare;

/** Reads the one list in which Proxmox mixes hosts, machines and storages. */
export function readCluster(resources: unknown): Cluster {
  const nodes: Node[] = [], machines: Machine[] = [], storages = new Map<string, Storage>();
  for (const entry of v.parse(Entries, resources)) {
    if (entry.type === "node") nodes.push(readNode(entry));
    else if (entry.type === "lxc" || entry.type === "qemu") machines.push(readMachine(entry));
    else if (entry.type === "storage") {
      const storage = readStorage(entry), known = storages.get(storage.id);
      // A shared one is listed once per host: the entry kept is one where it is there, and always the same.
      if (!known || (!known.usage && storage.usage) || (!known.usage === !storage.usage && storage.node < known.node)) storages.set(storage.id, storage);
    }
    // Pools, virtual networks and what a later version adds are not shown here.
  }
  return {
    nodes: nodes.sort((a, b) => order(a.id, b.id)),
    machines: machines.sort((a, b) => a.id - b.id),
    storages: [...storages.values()].sort((a, b) => order(a.name, b.name) || order(a.node, b.node)),
  };
}

function readNode(entry: unknown): Node {
  const { node, status, cpu, maxcpu, mem, maxmem, uptime } = v.parse(NodeEntry, entry);
  return { id: node, load: status === "online" ? { processor: cpu, cores: maxcpu, memory: { used: mem, total: maxmem }, uptime } : undefined };
}

function readMachine(entry: unknown): Machine {
  const { type, vmid, node, name, status, template, tags, lock, cpu, mem, disk, uptime, maxcpu, maxmem, maxdisk } = v.parse(MachineEntry, entry);
  const kind = type === "lxc" ? "container" : "virtualMachine";
  const load: MachineLoad = { processor: cpu, memory: mem, disk: kind === "container" ? disk : undefined, uptime };
  const state: Machine["state"] =
    template ? { is: "template" }
    : status === "stopped" || status === "unknown" ? { is: status }
    // Also `prelaunch` or `io-error`: it is there, and holds its memory.
    : { is: status === "paused" ? "paused" : "running", load };
  return {
    id: vmid, node, kind, state,
    // Proxmox only knows the number of a machine it has just made, or whose host is away.
    name: name ?? `${kind === "container" ? "CT" : "VM"} ${vmid}`,
    limits: { cores: maxcpu, memory: maxmem, disk: maxdisk },
    tags: tags.split(/[;,\s]+/).filter(Boolean),
    lock: lock ?? undefined,
  };
}

function readStorage(entry: unknown): Storage {
  const { storage, node, status, shared, disk, maxdisk, content, plugintype } = v.parse(StorageEntry, entry);
  return {
    id: shared ? storage : `${node}/${storage}`, name: storage, node, isShared: shared, usage: status === "available" ? { used: disk, total: maxdisk } : undefined,
    accepts: content.split(",").filter(Boolean), plugin: plugintype,
  };
}

/** A host that has just been switched on lists what it holds before it has looked at any of it. */
export function isStarting({ nodes, machines, storages }: Cluster, id: string): boolean {
  const load = nodes.find(node => node.id === id)?.load;
  return load !== undefined && load.uptime < 300 && machines.every(machine => machine.node !== id || machine.state.is === "unknown") && storages.every(storage => storage.node !== id || !storage.usage);
}

/** With what was known of the machines it only gives the number of. */
export function recalling(cluster: Cluster, earlier: Cluster | undefined): Cluster {
  const machines = cluster.machines.map(machine => {
    const known = machine.state.is === "unknown" ? earlier?.machines.find(({ id, kind }) => id === machine.id && kind === machine.kind) : undefined;
    return known ? { ...machine, name: known.name, limits: known.limits, tags: known.tags } : machine;
  });
  return { ...cluster, machines };
}

/** Those a host reaches that take something of this kind. */
export const storagesWithin = ({ storages }: Cluster, node: string, content: string): Storage[] => storages.filter(storage => storage.accepts.includes(content) && storage.usage && (storage.isShared || storage.node === node));
/** Those that take the disks of a machine. */
export const diskStorages = (cluster: Cluster, { node, kind }: Pick<Machine, "node" | "kind">): Storage[] => storagesWithin(cluster, node, kind === "container" ? "rootdir" : "images");
export const roomiest = (storages: readonly Storage[]): Storage | undefined => storages.toSorted((a, b) => (b.usage ? free(b.usage) : 0) - (a.usage ? free(a.usage) : 0))[0];

/** A storage made of files, where a disk has a format. */
const ofFiles = new Set(["dir", "nfs", "cifs", "glusterfs", "cephfs", "btrfs"]);
export const holdsFiles = ({ plugin }: Storage): boolean => ofFiles.has(plugin);
