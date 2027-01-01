import type { Refusal } from "../../bridge.ts";
import { type Cluster, loadOf } from "../proxmox/cluster.ts";
import { machineOf, type Task } from "../proxmox/tasks.ts";
import type { Subject } from "../shell/place.ts";
import { failureOfTask, taskWords } from "../words/tasks.ts";

/** `done`: a long task is over. `outage`: a machine or a server stops by itself. */
export const newsKinds = ["done", "failure", "outage"] as const;
export type NewsKind = (typeof newsKinds)[number];
/** Something that has just happened on a server, worth telling somebody who looks elsewhere. @property place where it can be looked at */
export type News = { kind: NewsKind; title: string; detail: string; place: Subject };
/** What is known of a server at one moment, to be compared with the next. @property silence for how many seconds it has not answered, nothing when it does */
export type Report = { name: string; cluster: Cluster; tasks: Task[]; silence: number | undefined };

/** Under that, somebody has hardly had the time to look elsewhere. */
const longTask = 15;
/** A network that hiccups is no news. */
const longSilence = 60;

export const newsBetween = (old: Report, now: Report): News[] => [...ofTasks(old, now), ...ofMachines(old, now), ...ofSilence(old, now)];

/** Those that were seen running, and are over. */
function ofTasks(old: Report, now: Report): News[] {
  const running = new Set(old.tasks.filter(({ outcome }) => !outcome).map(({ id }) => id));
  return now.tasks.flatMap((task): News[] => {
    const { title, family } = taskWords(task.kind);
    if (!running.has(task.id) || !task.outcome || family === "consoles") return [];
    const machine = machineOf(task), subject = [...now.cluster.machines, ...old.cluster.machines].find(({ id }) => id === machine)?.name ?? now.name, failure = failureOfTask(task);
    if (failure) return [{ kind: "failure", title: `${title}\u00A0: échec`, detail: `${subject}. ${failure}`, place: { is: "tasks", task: task.id } }];
    return (task.endedAt ?? 0) - task.startedAt < longTask ? [] : [{ kind: "done", title: `${title}\u00A0: terminé`, detail: subject, place: now.cluster.machines.some(({ id }) => id === machine) ? { is: "machine", id: machine!, tab: "summary" } : { is: "tasks", task: task.id } }];
  });
}
/** Those that were on and are off, when nobody has asked for it. A host that starts again took its machines down with it, and wakes them itself. */
function ofMachines(old: Report, now: Report): News[] {
  const uptime = ({ cluster }: Report, node: string) => cluster.nodes.find(({ id }) => id === node)?.load?.uptime, tasks = [...now.tasks, ...old.tasks];
  return now.cluster.machines.flatMap((machine): News[] => {
    const before = old.cluster.machines.find(({ id }) => id === machine.id), hasRestarted = (uptime(old, machine.node) ?? 0) > (uptime(now, machine.node) ?? 0);
    if (machine.state.is !== "stopped" || machine.lock || hasRestarted || !before || !loadOf(before)) return [];
    const isAsked = tasks.some(task => (machineOf(task) === undefined ? task.kind.startsWith("stopall") : machineOf(task) === machine.id && ["power", "backups", "snapshots"].includes(taskWords(task.kind).family)));
    return isAsked ? [] : [{ kind: "outage", title: `${machine.name} s’est arrêtée`, detail: `Personne ne l’a demandé sur ${now.name}`, place: { is: "machine", id: machine.id, tab: "summary" } }];
  });
}
function ofSilence(old: Report, now: Report): News[] {
  const [wasLong, isLong] = [old, now].map(({ silence = 0 }) => silence >= longSilence), place: Subject = { is: "server" };
  if (isLong && !wasLong) return [{ kind: "outage", title: `${now.name} ne répond plus`, detail: "Depuis une minute", place }];
  return wasLong && now.silence === undefined ? [{ kind: "outage", title: `${now.name} répond de nouveau`, detail: "", place }] : [];
}

/** Compares a server with what it was, each time it is heard of. */
export class NewsDesk {
  #last: Report | undefined;
  #silentSince: number | undefined;

  hear(name: string, { cluster, tasks, failure }: { cluster: Cluster | undefined; tasks: Task[]; failure: Refusal | undefined }, now = Date.now()): News[] {
    if (!cluster) return [];
    this.#silentSince = failure ? (this.#silentSince ?? now) : undefined;
    const report: Report = { name, cluster, tasks, silence: this.#silentSince === undefined ? undefined : (now - this.#silentSince) / 1000 }, last = this.#last;
    this.#last = report;
    return last ? newsBetween(last, report) : [];
  }
}
