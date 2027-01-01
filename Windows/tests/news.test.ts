import assert from "node:assert/strict";
import { test } from "node:test";
import { type News, NewsDesk, newsBetween, type Report } from "../src/page/news/news.ts";
import { commonStorages, sentence, targetsOf } from "../src/page/overview/crowd.ts";
import { type Cluster, type Machine, readCluster } from "../src/page/proxmox/cluster.ts";
import type { Task } from "../src/page/proxmox/tasks.ts";
import { recorded } from "./recorded.ts";

const cluster = readCluster(recorded("resources")), silent: Report = { name: "aris", cluster, tasks: [], silence: undefined };
const task = (kind: string, subject: string, more: Partial<Task> = {}): Task => ({ id: `UPID:${kind}:${subject}`, kind, subject, user: "root@pam", startedAt: 1_000, endedAt: undefined, outcome: undefined, ...more });
const over = (own: Task, lasted: number, outcome: Task["outcome"] = { is: "succeeded" }): Task => ({ ...own, endedAt: own.startedAt + lasted, outcome });
const without = (id: number, state: Machine["state"] = { is: "stopped" }): Cluster => ({ ...cluster, machines: cluster.machines.map(machine => (machine.id === id ? { ...machine, state } : machine)) });
const titles = (news: News[]) => news.map(({ kind, title }) => `${kind} ${title.replace(/\u00A0/g, " ")}`);

test("a task is told when it was long, or when it failed", () => {
  const backup = task("vzdump", "109"), start = task("vzstart", "109"), console = task("vncproxy", "110"), old = { ...silent, tasks: [backup, start, console] };
  const news = newsBetween(old, { ...silent, tasks: [over(backup, 300), over(start, 3), over(console, 900)] });
  assert.deepEqual(titles(news), ["done Sauvegarde : terminé"]);
  assert.deepEqual([news[0]?.detail, news[0]?.place], ["labo-intranet-dev", { is: "machine", id: 109, tab: "summary" }]);
  const failed = newsBetween(old, { ...silent, tasks: [over(start, 3, { is: "failed", reason: "no space" })] });
  assert.deepEqual([titles(failed), failed[0]?.place.is], [["failure Démarrage : échec"], "tasks"]);
  assert.deepEqual(newsBetween(silent, { ...silent, tasks: [over(backup, 300)] }), [], "it was never seen running");
});

test("a machine that goes off by itself is told, one that was turned off is not", () => {
  assert.deepEqual(titles(newsBetween(silent, { ...silent, cluster: without(109) })), ["outage labo-intranet-dev s’est arrêtée"]);
  assert.deepEqual(newsBetween(silent, { ...silent, cluster: without(109), tasks: [over(task("vzshutdown", "109"), 4)] }), []);
  assert.deepEqual(newsBetween(silent, { ...silent, cluster: without(109), tasks: [over(task("stopall", ""), 4)] }), []);
  const restarted: Cluster = { ...without(109), nodes: cluster.nodes.map(node => ({ ...node, load: node.load && { ...node.load, uptime: 20 } })) };
  assert.deepEqual(newsBetween(silent, { ...silent, cluster: restarted }), []);
});

test("a server is only missed after a minute", () => {
  const desk = new NewsDesk(), away = { cluster, tasks: [], failure: { kind: "unreachable", message: "" } as const }, back = { ...away, failure: undefined };
  const heard = [[back, 0], [away, 3_000], [away, 40_000], [away, 64_000], [away, 80_000], [back, 90_000], [away, 93_000], [back, 96_000]] as const;
  assert.deepEqual(heard.map(([known, at]) => titles(desk.hear("aris", known, at))).flat(), ["outage aris ne répond plus", "outage aris répond de nouveau"]);
});

test("a command only goes to the machines it makes sense for", () => {
  const machines = without(109).machines, ids = (action: Parameters<typeof targetsOf>[0]) => targetsOf(action, machines, id => id === 110).map(({ id }) => id);
  assert.deepEqual([ids("start"), ids("shutdown"), ids("backUp")], [[109], [100, 108], [100, 108, 109]]);
  assert.equal(sentence(machines.slice(0, 3)), "accueil-web, vitrine-web et labo-intranet-dev");
  const [local, lvm] = cluster.storages;
  assert.deepEqual(commonStorages([[local!, lvm!], [lvm!]]).map(({ name }) => name), [lvm!.name]);
});
