import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { cardSettings, cardsOf } from "../src/page/proxmox/configuration/cards.ts";
import { changeBetween } from "../src/page/proxmox/configuration/change.ts";
import { Configuration, type Setting } from "../src/page/proxmox/configuration/configuration.ts";
import { canGrow, disksOf, formatOf, isPlanned, sizeOf, storageOf } from "../src/page/proxmox/configuration/disks.ts";
import { bootDevices, cloudInit, container, device, disk, firmware, identity, settings, virtual } from "../src/page/proxmox/configuration/settings.ts";
import { recorded } from "./recorded.ts";

const machines = recorded("configurations") as Record<string, Record<string, unknown>>;
const read = (id: string) => new Configuration(Object.fromEntries(Object.entries(machines[id]!).map(([option, value]) => [option, String(value)])));
const vm = read("110"), ct = read("109");
const of = (options: Record<string, string>) => new Configuration(options);
/** What would be sent after a change. */
const sent = <Value>(before: Configuration, setting: Setting<Value>, value: Value) => changeBetween(before, before.with(setting, value));

test("a real virtual machine, as it is set up", () => {
  assert.deepEqual(
    [vm.get(settings.name("virtualMachine")), vm.get(settings.cores), vm.get(settings.memory), vm.get(virtual.minimumMemory), vm.get(virtual.processorModel), vm.get(virtual.usesGuestAgent), vm.get(virtual.display), vm.get(virtual.firmware), vm.get(firmware.hasSecureBootKeys)],
    ["home-lab", 6, 10 * 1024 ** 3, 0, "host", true, "serial0", "ovmf", true],
  );
  assert.deepEqual(disksOf(vm).map(({ slot, size, use }) => [slot, size, use.is]), [["scsi0", 80 * 1024 ** 3, "data"], ["ide2", undefined, "media"], ["efidisk0", 4 * 1024 ** 2, "firmware"]]);
  assert.deepEqual(cardsOf(vm, "virtualMachine"), [{ slot: "net0", name: "virtio", hardwareAddress: "BC:24:11:4A:7E:BB", bridge: "vmbr0", vlan: null, hasFirewall: true, isUnplugged: false, address: "dhcp" }]);
  assert.deepEqual(vm.get(bootDevices), ["scsi0"]);
  assert.equal(vm.get(identity).uuid, "5f0c2d1e-7a3b-4c6d-9e8f-0a1b2c3d4e5f");
});

test("a real container", () => {
  assert.deepEqual(disksOf(ct).map(({ slot, use }) => [slot, use]), [["rootfs", { is: "data" }], ["mp0", { is: "folder", path: "/srv/data" }]]);
  assert.equal(cardsOf(ct, "container")[0]?.name, "eth0");
  assert.deepEqual([ct.get(container.allowsNesting), ct.get(container.isUnprivileged), ct.get(settings.tags)], [true, true, ["private-dev", "labo-intranet"]]);
});

describe("nothing is sent for what has not changed", () => {
  const common = Object.values(settings).filter(setting => typeof setting !== "function");
  const all = [
    ["110", vm, [...common, ...Object.values(virtual), ...Object.values(cloudInit), ...Object.values(firmware), bootDevices, identity, cardSettings.bridge("net0"), cardSettings.model("net0"), cardSettings.hardwareAddress("net0", "virtualMachine"), disk.discards("scsi0"), disk.cache("scsi0"), device.serialPort("serial0")]],
    ["109", ct, [...common, ...Object.values(container), disk.folder("mp0"), disk.isBackedUp("mp0"), cardSettings.address("net0", "container"), cardSettings.hardwareAddress("net0", "container")]],
  ] as unknown as [string, Configuration, Setting<unknown>[]][];
  for (const [id, configuration, each] of all) test(id, () => {
    for (const setting of each) assert.deepEqual(sent(configuration, setting, configuration.get(setting)), { values: {}, removals: [] }, setting.id);
  });
});

describe("what is sent for a change", () => {
  test("only the option that holds it, with all it held", () => {
    assert.deepEqual(sent(vm, disk.cache("scsi0"), "writeback"), { values: { scsi0: "local-lvm:vm-110-disk-1,discard=on,size=80G,ssd=1,cache=writeback" }, removals: [] });
    assert.deepEqual(sent(vm, cardSettings.model("net0"), "e1000"), { values: { net0: "e1000=BC:24:11:4A:7E:BB,bridge=vmbr0,firewall=1" }, removals: [] });
    assert.deepEqual(sent(vm, settings.memory, 8 * 1024 ** 3), { values: { memory: "8192" }, removals: [] });
  });
  test("the usual value takes the option away", () => {
    assert.deepEqual(sent(vm, settings.startsAtBoot, false), { values: {}, removals: ["onboot"] });
    assert.deepEqual(sent(vm, virtual.usesGuestAgent, false), { values: {}, removals: ["agent"] });
    assert.deepEqual(sent(vm, virtual.display, "std"), { values: {}, removals: ["vga"] });
    assert.deepEqual(sent(vm, settings.memory, 512 * 1024 ** 2), { values: { memory: "512" }, removals: [] }, "Proxmox refuses to forget this one");
  });
  test("what Proxmox demands with the rest", () => {
    assert.deepEqual(sent(of({}), virtual.trimsClonedDisks, true).values, { agent: "0,fstrim_cloned_disks=1" });
    assert.deepEqual(sent(of({}), virtual.processorFlags, ["+aes"]).values, { cpu: "kvm64,flags=+aes" });
    assert.deepEqual(sent(of({}), device.watchdogAction, "pause").values, { watchdog: "i6300esb,action=pause" });
  });
  test("put back, it leaves nothing to send", () => {
    const changed = vm.with(virtual.display, "std").with(disk.cache("scsi0"), "writeback");
    assert.deepEqual(changeBetween(vm, changed.with(virtual.display, "serial0").with(disk.cache("scsi0"), "none")), { values: {}, removals: [] });
  });
  test("a gateway only goes with a fixed address", () => {
    const fixed = ct.with(cardSettings.address("net0", "container"), "192.168.1.9/24").with(cardSettings.gateway("net0", "container"), "192.168.1.1");
    assert.match(changeBetween(ct, fixed).values.net0 ?? "", /ip=192\.168\.1\.9\/24.*gw=192\.168\.1\.1$/);
    assert.doesNotMatch(changeBetween(ct, fixed.with(cardSettings.address("net0", "container"), "dhcp")).values.net0 ?? "", /gw=/);
  });
  test("a disk that is taken out leaves the boot order, and one plugged in again is not destroyed", () => {
    const order = vm.with(bootDevices, ["scsi0", "net0"]).withOption("net0", undefined);
    assert.deepEqual(changeBetween(vm, order), { values: {}, removals: ["net0"] });
    const unused = of({ unused0: "local-lvm:vm-1-disk-0" });
    assert.deepEqual(changeBetween(unused, unused.withOption("unused0", undefined).withOption("scsi1", "local-lvm:vm-1-disk-0")), { values: { scsi1: "local-lvm:vm-1-disk-0" }, removals: [] });
  });
  test("what Proxmox writes alone is never sent", () => assert.deepEqual(sent(ct, container.isUnprivileged, false), { values: {}, removals: [] }));
});

test("the password of cloud-init is never sent back", () => {
  const known = of({ cipassword: "**********" });
  assert.deepEqual(sent(known, cloudInit.password, "**********"), { values: {}, removals: [] });
  assert.deepEqual(sent(known, cloudInit.password, "**********neuf").values, { cipassword: "neuf" });
  assert.deepEqual(sent(known, cloudInit.password, "***"), { values: {}, removals: ["cipassword"] });
});

test("the boot order, as older versions wrote it", () => {
  const options = { bootdisk: "scsi0", scsi0: "a:1", ide2: "a:iso/x.iso,media=cdrom", net0: "virtio" };
  assert.deepEqual(of(options).get(bootDevices), ["scsi0", "ide2", "net0"]);
  assert.deepEqual(of({ ...options, boot: "dn" }).get(bootDevices), ["ide2", "net0"]);
  assert.deepEqual(of({ ...options, boot: "" }).get(bootDevices), []);
  assert.deepEqual(sent(of(options), bootDevices, []).values, { boot: "" });
});

test("the label of a machine, coded as the web interface does", () => {
  const value = { ...vm.get(identity), product: "Maison été" };
  const { smbios1 = "" } = sent(vm, identity, value).values;
  assert.equal(smbios1, "uuid=5f0c2d1e-7a3b-4c6d-9e8f-0a1b2c3d4e5f,product=TWFpc29uIMOpdMOp,base64=1");
  assert.deepEqual(of({ smbios1 }).get(identity), value);
});

test("disks: their size, what holds them, and whether they can grow", () => {
  const disks = disksOf(of({ scsi0: "nas:110/vm-110-disk-0.qcow2,size=32G", scsi1: "local-lvm:12", ide0: "none,media=cdrom", unused3: "local-lvm:vm-1-disk-9", sata0: "/dev/sdb" }));
  assert.deepEqual(disks.map(disk => [disk.slot, storageOf(disk), formatOf(disk), isPlanned(disk), canGrow(disk)]), [
    ["scsi0", "nas", "qcow2", false, true], ["scsi1", "local-lvm", undefined, true, false], ["sata0", undefined, undefined, false, false], ["ide0", undefined, undefined, false, false], ["unused3", "local-lvm", undefined, false, false],
  ]);
  assert.deepEqual(["32G", "512M", "4194304", "1.5T", "x"].map(sizeOf), [32 * 1024 ** 3, 512 * 1024 ** 2, 4_194_304, 1.5 * 1024 ** 4, undefined]);
});
