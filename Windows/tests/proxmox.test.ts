import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { readAddresses } from "../src/page/proxmox/addresses.ts";
import { isStarting, loadOf, readCluster, recalling } from "../src/page/proxmox/cluster.ts";
import { readHostHistory } from "../src/page/proxmox/history.ts";
import { readHost } from "../src/page/proxmox/host.ts";
import { machineOf, readTasks } from "../src/page/proxmox/tasks.ts";
import { taskWords } from "../src/page/words/tasks.ts";
import { recorded } from "./recorded.ts";

describe("the list of a cluster", () => {
  test("a real server", () => {
    const { nodes, machines, storages } = readCluster(recorded("resources"));
    assert.deepEqual(nodes.map(({ id, load }) => [id, load?.cores, load?.memory.total]), [["aris", 12, 16_537_030_656]]);
    assert.deepEqual(machines.map(({ id, kind, name }) => `${id} ${kind} ${name}`), ["100 container accueil-web", "108 container vitrine-web", "109 container labo-intranet-dev", "110 virtualMachine home-lab"]);
    assert.deepEqual(machines[2]?.tags, ["private-dev", "labo-intranet"]);
    assert.equal(loadOf(machines[0]!)?.disk, 691_171_328);
    assert.equal(loadOf(machines[3]!)?.disk, undefined, "a virtual machine does not say how full it is");
    assert.deepEqual(storages.map(({ id, usage }) => [id, usage?.total]), [["aris/local", 72_722_055_168], ["aris/local-lvm", 151_640_866_816]]);
  });

  test("a machine that is off, a model, and one nobody has looked at", () => {
    const { machines } = readCluster([
      { type: "qemu", vmid: "120", node: "a", status: "stopped", name: "off", maxmem: 1 },
      { type: "qemu", vmid: 121, node: "a", status: "stopped", template: "1", name: "model" },
      { type: "lxc", vmid: 122, node: "a", status: "unknown" },
      { type: "qemu", vmid: 123, node: "a", status: "io-error", mem: 5 },
    ]);
    assert.deepEqual(machines.map(({ name, state }) => [name, state.is]), [["off", "stopped"], ["model", "template"], ["CT 122", "unknown"], ["VM 123", "running"]]);
  });

  test("a shared storage is one thing, on a host where it is there", () => {
    const entry = (node: string, status: string) => ({ type: "storage", storage: "nas", node, status, shared: 1, disk: 1, maxdisk: 2 });
    const { storages } = readCluster([entry("a", "unknown"), entry("c", "available"), entry("b", "available")]);
    assert.deepEqual(storages.map(({ id, node }) => [id, node]), [["nas", "b"]]);
  });

  test("a host that starts keeps the names that were known", () => {
    const before = readCluster(recorded("resources"));
    const now = readCluster([{ type: "node", node: "aris", status: "online", uptime: 40, maxcpu: 12, cpu: 0.1, mem: 1, maxmem: 2 }, { type: "lxc", vmid: 100, node: "aris", status: "unknown" }]);
    assert.equal(isStarting(now, "aris"), true);
    assert.equal(isStarting(before, "aris"), false);
    assert.equal(recalling(now, before).machines[0]?.name, "accueil-web");
  });

  test("what is not a list is refused", () => assert.throws(() => readCluster({ surprise: true })));
});

test("what a host is made of", () => {
  assert.deepEqual(readHost(recorded("host")), {
    version: "8.4.21", kernel: "6.8.12-4-pve", processor: { name: "Intel Core i5-10500T", cores: 6, threads: 12 }, load: [0.14, 0.21, 0.23], swap: { used: 0, total: 8_589_930_496 },
  });
});

test("moments when nothing was measured are left out", () => {
  const samples = readHostHistory([{ time: 120, cpu: 0.2, memused: 1, memtotal: 4, netin: 3 }, { time: 60 }, { time: 0, cpu: "0.1", memused: 1, memtotal: 4 }]);
  assert.deepEqual(samples.map(({ at, processor, received }) => [at, processor, received]), [[0, 0.1, 0], [120, 0.2, 3]]);
});

test("only the cards Proxmox knows, and only what others can reach", () => {
  const configuration = { net0: "name=eth0,bridge=vmbr0,hwaddr=BC:24:11:3B:52:C1,ip=dhcp,type=veth", hostname: "vitrine-web" };
  assert.deepEqual(readAddresses(recorded("interfaces"), configuration), ["192.168.1.82", "2001:db8:8741:fd00:be24:11ff:fe3b:52c1"]);
  assert.deepEqual(readAddresses(recorded("interfaces"), { net0: "virtio=AA:AA:AA:AA:AA:AA" }), []);
  assert.deepEqual(readAddresses(null, configuration), []);
});

test("how a task went, and what it is called", () => {
  const entry = (status: string | undefined, type = "vzstart") => ({ upid: `UPID:${type}:${status}`, type, id: "109@local", starttime: 10, ...(status === undefined ? {} : { endtime: 12, status }) });
  assert.deepEqual(
    [undefined, "OK", "WARNINGS: 2", "unexpected status", "command failed"].map(status => readTasks([entry(status)])[0]?.outcome?.is),
    [undefined, "succeeded", "succeeded", "cutShort", "failed"],
  );
  assert.equal(machineOf(readTasks([entry("OK")])[0]!), 109);
  assert.deepEqual(["vzstart", "qmsuspend", "vzsuspend", "vzdump", "cephcreateosd", "nobodyknows"].map(kind => taskWords(kind).title), [
    "Démarrage", "Mise en veille prolongée", "Mise en pause", "Sauvegarde", "Création d’un OSD Ceph", "nobodyknows",
  ]);
});
