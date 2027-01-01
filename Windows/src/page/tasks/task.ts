import { coarse } from "../design/format.ts";
import type { Task } from "../proxmox/tasks.ts";

/** `4 s`. Nothing while it runs. */
export const lasted = ({ startedAt, endedAt }: Task): string | undefined => (endedAt === undefined ? undefined : coarse(Math.max(0, endedAt - startedAt)));

/** Newest first, each one once. What was read last says how it goes. */
export function updated(tasks: Task[], recent: Task[]): Task[] {
  const fresh = new Set(recent.map(({ id }) => id));
  return [...recent, ...tasks.filter(({ id }) => !fresh.has(id))].sort((a, b) => b.startedAt - a.startedAt || (a.id < b.id ? 1 : -1));
}

/** A line of a history: one task, or the same one done again and again without a problem. Newest first. */
export type Stretch = [Task, ...Task[]];

const isSame = (one: Task, other: Task): boolean =>
  one.outcome?.is === "succeeded" && other.outcome?.is === "succeeded" && one.kind === other.kind && one.subject === other.subject && one.user === other.user;

export function stretchesOf(tasks: Task[]): Stretch[] {
  const runs: Stretch[] = [];
  for (const task of tasks) {
    const last = runs.at(-1);
    if (last && isSame(task, last[0])) last.push(task);
    else runs.push([task]);
  }
  // Two in a row are still worth a line each.
  return runs.flatMap(run => (run.length > 2 ? [run] : run.map((task): Stretch => [task])));
}

/** How far a task is, from 0 to 1, from the last line that says so. Nothing for the many that do not. */
export function progressIn(log: string[]): number | undefined {
  for (const line of log.toReversed()) {
    // `INFO:  12% (9.6 GiB of 80.0 GiB) in 21s` for a backup, `progress 12% (read …)` to restore one, `transferred 1.0 GiB of 80.0 GiB (1.25%)` for a disk, ` 1% 35.3M 17s` for a download.
    const match = line.match(/^(?:INFO:|progress) +(\d+)% \(/) ?? line.match(/transferred .* \((\d+(?:\.\d+)?)%\)/) ?? line.match(/\s(\d+)% +[\d.,]+[KMGT]?\s/);
    if (match) return Math.min(1, Number(match[1]) / 100);
  }
  return undefined;
}

export type Tone = "plain" | "good" | "warning" | "failure";
/** A line of a log, and how it goes. Most of those of a backup start with `INFO: `, which says nothing. */
export function readLine(line: string): { prefix: string; text: string; tone: Tone } {
  const prefix = line.startsWith("INFO: ") ? "INFO: " : "", text = line.slice(prefix.length);
  return { prefix, text, tone: /^task ok/i.test(text) ? "good" : /^(task error|error|fatal|failed)/i.test(text) ? "failure" : /^(task warning|warn)/i.test(text) ? "warning" : "plain" };
}
