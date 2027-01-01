import * as v from "valibot";
import type { Link } from "../servers/link.ts";
import { readAddresses } from "./addresses.ts";
import { type Cluster, type Machine, readCluster } from "./cluster.ts";
import { readHostHistory, readMachineHistory, type Sample, type Span } from "./history.ts";
import { type HostDetails, readHost } from "./host.ts";
import { number, text } from "./loose.ts";
import { Unread } from "../servers/link.ts";
import { readTasks, type Task } from "./tasks.ts";
import { readVolumes, type Volume } from "./volumes.ts";

/** `["nodes", "pve", "lxc", "109"]` */
export const pathOf = ({ node, kind, id }: Pick<Machine, "node" | "kind" | "id">): string[] => ["nodes", node, kind === "container" ? "lxc" : "qemu", String(id)];

export const readingCluster = (link: Link): Promise<Cluster> => link.get(["cluster", "resources"], readCluster);
export const readingHost = (link: Link, node: string): Promise<HostDetails> => link.get(["nodes", node, "status"], readHost);
export const readingHostHistory = (link: Link, node: string, span: Span): Promise<Sample[]> => link.get(["nodes", node, "rrddata"], readHostHistory, { timeframe: span, cf: "AVERAGE" });
export const readingMachineHistory = (link: Link, machine: Machine, span: Span): Promise<Sample[]> => link.get([...pathOf(machine), "rrddata"], readMachineHistory, { timeframe: span, cf: "AVERAGE" });

/** Newest first. */
export const recentTasks = (link: Link): Promise<Task[]> => link.get(["cluster", "tasks"], readTasks);
/** Everything done to one machine that its host still remembers. Unless told otherwise, Proxmox stops after 50 and leaves out what is still running. */
export const tasksOf = (link: Link, { node, id }: Machine): Promise<Task[]> => link.get(["nodes", node, "tasks"], readTasks, { vmid: String(id), source: "all", limit: "1000" });

/** The machines that no scheduled backup takes. */
export const unplannedMachines = (link: Link): Promise<ReadonlySet<number>> =>
  link.get(["cluster", "backup-info", "not-backed-up"], entries => new Set(v.parse(v.array(v.object({ vmid: number })), entries).map(({ vmid }) => vmid)));

/** Empty when nobody inside can answer. */
export async function addressesOf(link: Link, machine: Machine): Promise<string[]> {
  const configuration = await link.get([...pathOf(machine), "config"], answer => answer);
  try {
    if (machine.kind === "container") return await link.get([...pathOf(machine), "interfaces"], cards => readAddresses(cards, configuration));
    return readAddresses(await askAgent(link, machine, "network-get-interfaces"), configuration);
  } catch (error) {
    if (isNobody(error)) return [];
    throw error;
  }
}

/** No guest agent inside, or no right to question it. */
export const isNobody = (error: unknown): boolean => error instanceof Unread && (error.refusal.kind === "rejected" || error.refusal.kind === "forbidden");

/** Nothing when the agent does not know the command: it puts an error in the result then. */
export const askAgent = (link: Link, machine: Machine, command: string): Promise<unknown> =>
  link.get([...pathOf(machine), "agent", command], answer => {
    const result = v.parse(v.nullish(v.object({ result: v.unknown() })), answer)?.result;
    return typeof result === "object" && result && "error" in result ? null : result;
  });

const nodeOf = (task: string): string => task.split(":")[1] ?? "";
const pathOfTask = (task: string): string[] => ["nodes", nodeOf(task), "tasks", task];
const wait = (milliseconds: number) => new Promise(resolve => setTimeout(resolve, milliseconds));

/** What a call that starts something answers: the task that does it. */
export const taskIn = (data: unknown): string => v.parse(v.pipe(v.string(), v.startsWith("UPID:")), data);

/** Every line a task has written. */
export const logOf = (link: Link, task: string): Promise<string[]> =>
  link.get([...pathOfTask(task), "log"], lines => v.parse(v.array(v.object({ n: number, t: text })), lines).sort((a, b) => a.n - b.n).map(({ t }) => t), { limit: "5000" });

/** Returns once the task has ended, with why it has not gone well. The server goes on without us: one that hiccups says nothing about it. */
export async function endOf(link: Link, task: string): Promise<string | undefined> {
  for (let pause = 300, silences = 0; ; pause = Math.min(pause * 1.5, 1500)) {
    try {
      const { status, exitstatus } = await link.get([...pathOfTask(task), "status"], answer => v.parse(v.object({ status: text, exitstatus: v.nullish(text, "") }), answer));
      if (status === "stopped") return failureIn(exitstatus, () => logOf(link, task));
      silences = 0;
    } catch (error) {
      silences += 1;
      if (!(error instanceof Unread) || error.refusal.kind !== "unreachable" || silences > 40) throw error;
    }
    await wait(pause);
  }
}

async function failureIn(status: string, log: () => Promise<string[]>): Promise<string | undefined> {
  if (status === "OK" || status.startsWith("WARNINGS")) return undefined;
  if (status === "unexpected status") return "Interrompue avant la fin";
  if (status !== "job errors") return status;
  // A backup only says that: its log knows which.
  const lines = await log().catch(() => []);
  return lines.map(line => line.match(/Backup of VM \d+ failed - (.+)/)?.[1]).findLast(Boolean) ?? status;
}

/** Ends a task before it is over. */
export const interrupt = (link: Link, task: string): Promise<unknown> => link.send("DELETE", pathOfTask(task));

/** A number nobody has. */
export const nextNumber = (link: Link): Promise<string> => link.get(["cluster", "nextid"], answer => v.parse(text, answer));

export type Where = { node: string; name: string };
const contentOf = ({ node, name }: Where): string[] => ["nodes", node, "storage", name, "content"];
export const volumesOn = (link: Link, storage: Where, parameters?: Record<string, string>): Promise<Volume[]> => link.get(contentOf(storage), readVolumes, parameters);
/** All of them: a list only gives their first line. */
export const notesOf = (link: Link, storage: Where, volume: string): Promise<string> => link.get([...contentOf(storage), volume], answer => v.parse(v.object({ notes: v.nullish(text, "") }), answer).notes);
export const annotate = (link: Link, storage: Where, volume: string, notes: string): Promise<unknown> => link.send("PUT", [...contentOf(storage), volume], { notes });
/** Proxmox then refuses to delete it, even to make room. */
export const protect = (link: Link, storage: Where, volume: string, isProtected: boolean): Promise<unknown> => link.send("PUT", [...contentOf(storage), volume], { protected: isProtected ? "1" : "0" });
/** The task that does it, when there is one. */
export const deleteVolume = async (link: Link, storage: Where, volume: string): Promise<string | undefined> => v.parse(v.nullish(v.string()), await link.send("DELETE", [...contentOf(storage), volume])) ?? undefined;
/** How the machine was set up when it was backed up, as written in its configuration file. */
export const heldConfiguration = (link: Link, { node }: Where, backup: string): Promise<string> => link.get(["nodes", node, "vzdump", "extractconfig"], answer => v.parse(v.string(), answer), { volume: backup });
