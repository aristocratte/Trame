import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { amount, amountOf, coarse, percent } from "../src/page/design/format.ts";
import { curve } from "../src/page/history/curve.ts";
import { amountMarks, shareMarks, speedMarks } from "../src/page/history/scale.ts";
import { ticks } from "../src/page/history/span.ts";
import { sampleAt, trace } from "../src/page/history/trace.ts";
import { attentions } from "../src/page/overview/attention.ts";
import { figure } from "../src/page/overview/figure.ts";
import { sorted } from "../src/page/overview/order.ts";
import { type Cluster, readCluster } from "../src/page/proxmox/cluster.ts";
import type { Sample } from "../src/page/proxmox/history.ts";
import type { Task } from "../src/page/proxmox/tasks.ts";
import { storageTitle } from "../src/page/words/storages.ts";
import { recorded } from "./recorded.ts";

const plain = (text: string) => text.replace(/[\u00A0\u202F]/g, " ");
const sample = (at: number, processor = 0.1): Sample => ({ at, processor, memory: { used: 1, total: 4 }, received: 0, sent: 0, read: 0, written: 0 });

test("amounts, the way people say them", () => {
  assert.deepEqual([0, 900, 1536, 8.9 * 1024 ** 3, 209 * 1024 ** 3].map(amount).map(plain), ["0 o", "900 o", "1,5 Ko", "8,9 Go", "209 Go"]);
  assert.equal(plain(amountOf(19_869_696, 268_435_456)), "18,9 / 256 Mo");
  assert.deepEqual([0, 0.0154, 0.0999, 0.476, 1].map(percent).map(plain), ["0 %", "1,5 %", "10 %", "48 %", "100 %"]);
  assert.deepEqual([4, 720, 31_320, 2_611_612].map(coarse).map(plain), ["4 s", "12 min", "8 h", "30 j"]);
});

describe("what deserves a look", () => {
  const cluster = readCluster(recorded("resources")), now = 100_000;
  const task = (kind: string, startedAt: number, outcome: Task["outcome"]): Task => ({ id: `${kind} ${startedAt}`, kind, subject: "109", user: "root@pam", startedAt, endedAt: undefined, outcome });
  const failed: Task["outcome"] = { is: "failed", reason: "command failed" };

  test("nothing when all is well", () => assert.deepEqual(attentions(cluster, [], new Set(), now), []));

  test("machines that no backup takes", () => {
    assert.equal(attentions(cluster, [], new Set([100, 108, 109, 110]), now)[0]?.title, "4 machines n’ont pas de sauvegarde planifiée");
    assert.equal(attentions(cluster, [], new Set([110]), now)[0]?.title, "home-lab n’a pas de sauvegarde planifiée");
    assert.deepEqual(attentions(cluster, [], undefined, now), [], "nobody knows yet");
  });

  test("a task that failed, until the same has gone well", () => {
    assert.equal(plain(attentions(cluster, [task("vzdump", 90_000, failed)], undefined, now)[0]?.title ?? ""), "Sauvegarde : labo-intranet-dev a échoué");
    assert.deepEqual(attentions(cluster, [task("vzdump", 90_000, failed), task("vzdump", 95_000, { is: "succeeded" })], undefined, now), []);
    assert.deepEqual(attentions(cluster, [task("vzdump", 1_000, failed)], undefined, now), [], "too long ago");
    assert.deepEqual(attentions(cluster, [task("vncproxy", 90_000, failed)], undefined, now), [], "a console");
  });

  test("a full storage, and more memory promised than there is", () => {
    const full: Cluster = { ...cluster, storages: [{ ...cluster.storages[0]!, usage: { used: 90, total: 100 } }] };
    assert.equal(plain(attentions(full, [], undefined, now)[0]?.title ?? ""), "local est plein à 90 %");
    const greedy: Cluster = { ...cluster, machines: cluster.machines.map(machine => ({ ...machine, limits: { ...machine.limits, memory: 8 * 1024 ** 3 } })) };
    assert.equal(attentions(greedy, [], undefined, now)[0]?.remedy, "Régler accueil-web");
  });
});

test("the figures of a host, and what is said when nothing was measured", () => {
  const cluster = readCluster(recorded("resources")), node = cluster.nodes[0]!, moment = { ...sample(1000), received: 2048, sent: 1024 };
  const words = (...args: Parameters<typeof figure>) => `${plain(figure(...args).value)}, ${plain(figure(...args).note)}`;
  assert.equal(words("processor", node, cluster, [], 0), "1,5 %, sur 12 threads");
  assert.equal(words("disk", node, cluster, [], 0), "75,6 Go, sur 209 Go");
  assert.equal(words("network", node, cluster, [{ ...moment, at: 940, received: 4096 }, moment], 1050), "2 Ko/s, reçus, 1 Ko/s envoyés");
  assert.equal(figure("network", node, cluster, [{ ...moment, at: 940, received: 4096 }, moment], 1050).share, 0.5);
  assert.equal(words("network", node, cluster, [moment], 2000), "–, aucune mesure récente");
  assert.equal(words("memory", { id: "aris", load: undefined }, cluster, [], 0), "–, le serveur ne répond pas");
});

test("machines without an address come last, whichever way", () => {
  const { machines } = readCluster(recorded("resources")), addresses = { 100: ["192.168.1.74"], 109: ["192.168.1.9"] };
  const ids = (...args: Parameters<typeof sorted>) => sorted(...args).map(({ id }) => id);
  assert.deepEqual(ids(machines, "address", "up", addresses), [109, 100, 108, 110]);
  assert.deepEqual(ids(machines, "address", "down", addresses), [100, 109, 108, 110]);
  assert.deepEqual(ids(machines, "memory", "down", addresses), [110, 109, 100, 108]);
});

describe("history", () => {
  test("round figures up to the ceiling", () => {
    assert.deepEqual(shareMarks(0.0354).map(mark => Math.round(mark * 100)), [0, 1, 2, 3, 4]);
    assert.deepEqual(shareMarks(0.83).map(mark => Math.round(mark * 100)), [0, 20, 40, 60, 80, 100]);
    assert.deepEqual(speedMarks(7_700).map(mark => mark / 1024), [0, 2, 4, 6, 8]);
    assert.deepEqual(speedMarks(900 * 1024).map(mark => mark / 1024), [0, 256, 512, 768, 1024]);
    assert.deepEqual(amountMarks(4 * 1024 ** 3).map(mark => mark / 1024 ** 3), [0, 1, 2, 3, 4]);
  });

  test("a line is cut where nothing was measured", () => {
    const line = trace([...Array(10)].map((_, index) => sample(index * 60)).concat([...Array(5)].map((_, index) => sample(1800 + index * 60))), "hour", 2100);
    assert.deepEqual(line.stretches.map(stretch => stretch.length), [10, 5]);
    assert.equal(line.isFresh, true);
    assert.equal(line.end, 2040, "the last measure is at the edge");
    assert.equal(sampleAt(line, 130)?.at, 120);
    assert.equal(sampleAt(line, 1200), undefined);
  });

  test("old measures leave the end of the period empty", () => assert.equal(trace([sample(0), sample(60)], "hour", 3000).isFresh, false));

  test("many measures are averaged", () => {
    const line = trace([...Array(3600)].map((_, index) => sample(index, index % 2)), "hour", 3600);
    assert.ok(line.stretches[0]!.length <= 96);
    assert.ok(Math.abs(line.stretches[0]![10]!.processor - 0.5) < 0.02);
  });

  test("round moments under it", () => {
    const start = new Date(2027, 0, 1, 1, 4).getTime() / 1000;
    assert.deepEqual(ticks("hour", start, start + 3600).map(at => new Date(at * 1000).getMinutes()), [10, 20, 30, 40, 50, 0]);
    assert.ok(ticks("month", start, start + 30 * 86_400).every(at => new Date(at * 1000).getDay() === 1));
  });

  test("the curve never goes past a point", () => {
    const path = curve([{ x: 0, y: 10 }, { x: 10, y: 10 }, { x: 20, y: 0 }, { x: 30, y: 10 }]);
    const heights = [...path.matchAll(/,(-?[\d.]+)/g)].map(match => Number(match[1]));
    assert.ok(Math.min(...heights) >= 0 && Math.max(...heights) <= 10, path);
  });
});

test("storages of the same name are told apart once there are several hosts", () => {
  const cluster = readCluster(recorded("resources")), local = cluster.storages.find(({ name }) => name === "local")!, both: Cluster = { ...cluster, nodes: [...cluster.nodes, { id: "bis", load: undefined }] };
  assert.deepEqual([storageTitle(local, cluster), storageTitle(local, both), storageTitle({ ...local, isShared: true }, both)], ["local", "local sur aris", "local"]);
});
