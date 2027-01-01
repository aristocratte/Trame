import assert from "node:assert/strict";
import { test } from "node:test";
import { Configuration } from "../src/page/proxmox/configuration/configuration.ts";
import { diskIn } from "../src/page/proxmox/configuration/disks.ts";
import { disk, settings, virtual } from "../src/page/proxmox/configuration/settings.ts";
import { movedInto, obstacleTo, scaleOf, slotForDisc, slotForDisk, wordsOf } from "../src/page/machines/hardware/drives.ts";
import { readMemory, sayMemory, withHugePages } from "../src/page/machines/hardware/memory.ts";
import { Part } from "../src/page/machines/hardware/part.ts";
import { groupedModels, readThreads, splitsOf, threadsFlaw, totalIn, withTotal, writeThreads } from "../src/page/machines/hardware/processor.ts";
import { balance, barOf, given, guaranteeing, nearest, pulled, readAmount, stepped, type Supply } from "../src/page/machines/hardware/share.ts";

const MiB = 1024 ** 2, GiB = 1024 ** 3, plain = (text: string | undefined) => text?.replaceAll("\u00A0", " ");
const memory: Supply = { good: { is: "memory", by: MiB }, total: 16 * GiB, others: [{ id: 1, name: "a", amount: 4 * GiB }, { id: 2, name: "b", amount: GiB / 16 }] };
const threads: Supply = { good: { is: "threads", by: 2 }, total: 12, others: [{ id: 1, name: "a", amount: 3 }] };

test("memory is read the way people type it", () => {
  assert.equal(readMemory("4", GiB), 4 * GiB);
  assert.equal(readMemory("1,5 Go", GiB), 1.5 * GiB);
  assert.equal(readMemory("1536 mo", GiB), 1536 * MiB);
  // Nobody means 3 Mo, nor 512 Go on a host that has 16.
  assert.equal(readMemory("3", 512 * MiB), 3 * GiB);
  assert.equal(readMemory("512", 2 * GiB, 16 * GiB), 512 * MiB);
  for (const text of ["", "go", "4 x", "-1"]) assert.equal(readMemory(text, GiB), undefined);
  assert.deepEqual([10 * GiB, 2.25 * GiB, 3000 * MiB].map(bytes => plain(sayMemory(bytes))), ["10 Go", "2,25 Go", "3000 Mo"]);
});

test("an amount moves by round steps, and stops where Proxmox does", () => {
  assert.equal(nearest(memory.good, 3.1 * GiB), 3 * GiB);
  assert.equal(stepped(memory, { amount: 4 * GiB, held: 0 }, 1).amount, 4.5 * GiB);
  assert.equal(stepped(memory, { amount: 4 * GiB, held: 0 }, -1).amount, 3.75 * GiB);
  assert.equal(stepped(threads, { amount: 12, held: 0 }, 1).amount, 12);
  assert.equal(stepped(threads, { amount: 2, held: 0 }, -1).amount, 2);
  assert.equal(readAmount(threads, "5 cœurs", 2), 6);
  // What is guaranteed holds a pull back, and gives way to a figure that is typed.
  const portion = guaranteeing(memory, { amount: 8 * GiB, held: 0 }, 4 * GiB);
  assert.equal(pulled(memory, portion, GiB, 16 * GiB).amount, 4 * GiB);
  assert.deepEqual(given(memory, portion, 2 * GiB), { amount: 2 * GiB, held: 0, guaranteed: 2 * GiB });
  assert.equal(plain(balance(memory.good, -GiB, false)), "Il manquera 1 Go");
});

test("a bar says what is free, what is shared twice and what does not exist", () => {
  const free = barOf(memory, { amount: 8 * GiB, held: 8 * GiB }, 1600)!;
  assert.deepEqual(free.pieces.map(({ kind }) => kind), ["kept"]);
  assert.ok(free.free && free.edge === 800);
  assert.deepEqual(free.neighbours.map(({ name }) => name), ["a", "b"]);
  const beyond = barOf(memory, { amount: 20 * GiB, held: 8 * GiB }, 1600)!;
  assert.deepEqual(beyond.pieces.map(({ kind }) => kind), ["kept", "excess", "beyond"]);
  assert.equal(beyond.span, 20 * GiB);
  assert.equal(beyond.free, undefined);
  assert.equal(barOf({ ...memory, total: undefined }, { amount: GiB, held: 0 }, 1600), undefined);
});

test("cores keep their sockets, and huge pages bring what they need", () => {
  const vm = new Configuration({ cores: "3", sockets: "2", vcpus: "6", memory: "3000" });
  assert.equal(totalIn(vm), 6);
  assert.deepEqual(withTotal(vm, 3).options, { cores: "2", sockets: "2", vcpus: "4", memory: "3000" });
  assert.deepEqual(splitsOf(6), [1, 2, 3, 6]);
  const huge = withHugePages(vm, "1024", vm);
  assert.deepEqual([huge.get(settings.memory), huge.get(virtual.hasNUMA)], [3 * GiB, true]);
  assert.equal(withHugePages(huge, "", vm).get(virtual.hasNUMA), false);
});

test("threads are written in runs, and only those the host has", () => {
  assert.equal(writeThreads(readThreads("9, 8,0,10-11")!), "0,8-11");
  assert.equal(threadsFlaw("0-11", 12), undefined);
  assert.equal(threadsFlaw("12", 12), "L’hôte s’arrête au thread 11");
  for (const text of ["a", "3-1", "1,,2", "0-99999"]) assert.ok(threadsFlaw(text, undefined), text);
  assert.deepEqual(groupedModels(["EPYC", "x86-64-v2-AES", "custom-mine", "EPYC-Rome"]).map(({ family, models }) => [family, ...models.map(({ name, year }) => `${name} ${year}`)]), [["custom", "custom-mine undefined"], ["generic", "x86-64-v2-AES 2010"], ["amd", "EPYC-Rome 2019", "EPYC 2017"]]);
});

test("a disk goes where there is room, without what its new bus cannot do", () => {
  const vm = new Configuration({ ostype: "l26", boot: "order=scsi0", scsi0: "a:vm-1-disk-0,ssd=1,iothread=1,size=8G", ide2: "none,media=cdrom" });
  assert.deepEqual([slotForDisk(vm), slotForDisc(vm)], ["scsi1", "ide0"]);
  assert.equal(slotForDisk(new Configuration({ ostype: "win11" })), "sata0");
  assert.equal(movedInto(new Part("scsi0", vm), "virtio1").text, "a:vm-1-disk-0,iothread=1,size=8G");
  assert.equal(movedInto(new Part("scsi0", vm), "sata1").text, "a:vm-1-disk-0,ssd=1,size=8G");
  assert.deepEqual(wordsOf(diskIn(vm, "scsi0")!, vm), { title: "Disque de démarrage", facts: ["scsi0", "a:vm-1-disk-0", "SSD, Thread dédié"] });
  assert.equal(new Part("scsi0", vm).with(disk.looksLikeSSD, false).with(disk.looksLikeSSD, true).text, vm.options.scsi0);
});

test("a disk is not moved under the feet of a container, nor before its changes are applied", () => {
  const own = { slot: "rootfs", volume: "a:b", size: GiB, use: { is: "data" } } as const, still = { kind: "container", isOn: false, isBusy: false, isProtected: false, change: undefined, hasOtherStorage: true, hasOtherMachine: true } as const;
  assert.equal(obstacleTo("move", own, still), undefined);
  assert.equal(obstacleTo("move", own, { ...still, isOn: true }), "Quand la machine est éteinte");
  assert.equal(obstacleTo("grow", own, { ...still, isOn: true }), undefined);
  assert.equal(obstacleTo("grow", own, { ...still, change: "unapplied" }), "Appliquez d’abord les modifications");
  assert.equal(obstacleTo("unplug", own, { ...still, isProtected: true }), "La machine est protégée");
  assert.deepEqual([scaleOf(32, 100).smallest, scaleOf(32, 100).suggestion, scaleOf(32, 100).largest], [33, 40, 132]);
});
