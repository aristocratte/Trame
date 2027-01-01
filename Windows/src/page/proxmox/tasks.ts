import * as v from "valibot";
import { number, text } from "./loose.ts";

/** A job in the activity of a server. */
export type Task = {
  /** Proxmox's own: `UPID:aris:…` */
  id: string;
  /** `vzstart`, `qmigrate`, `vzdump`… */
  kind: string;
  /** Usually the number of a machine. */
  subject: string | undefined;
  /** `root@pam`, and what it has used to come in when it was a token. */
  user: string;
  /** In seconds. */
  startedAt: number;
  endedAt: number | undefined;
  /** Nothing yet while it runs. A log cut short says that the host went off, or that it was killed. */
  outcome: undefined | { is: "succeeded" } | { is: "cutShort" } | { is: "failed"; reason: string };
};

const Entries = v.array(v.object({ upid: text, type: text, id: v.nullish(text), user: v.nullish(text, ""), starttime: number, endtime: v.nullish(number), status: v.nullish(text, "") }));

/** Newest first. */
export function readTasks(entries: unknown): Task[] {
  return v.parse(Entries, entries)
    .map(({ upid, type, id, user, starttime, endtime, status }): Task => ({ id: upid, kind: type, subject: id || undefined, user, startedAt: starttime, endedAt: endtime ?? undefined, outcome: endtime == null ? undefined : outcome(status) }))
    .sort((a, b) => b.startedAt - a.startedAt || (a.id < b.id ? 1 : -1));
}

function outcome(status: string): NonNullable<Task["outcome"]> {
  if (status === "OK" || status.startsWith("WARNINGS")) return { is: "succeeded" };
  if (status === "unexpected status" || status === "unable to read tail (got 0 bytes)") return { is: "cutShort" };
  return { is: "failed", reason: status };
}

/** The machine it is about: `109`, or the one in `109@local` for one of its files. */
export function machineOf(task: Task): number | undefined {
  const match = task.subject?.match(/^(\d+)(?:@|-|$)/);
  return match ? Number(match[1]) : undefined;
}
