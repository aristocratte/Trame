import assert from "node:assert/strict";
import { test } from "node:test";
import { matching, matchOf } from "../src/page/design/search.ts";
import { Draft, newNameFlaw, tidyName } from "../src/page/newMachine/draft.ts";
import { encrypted } from "../src/page/newMachine/password.ts";
import { addressFlaw, installerAddress, readInstaller } from "../src/page/newMachine/systems/address.ts";
import { nuanceOf, systemIn, titleOf, versionOf } from "../src/page/newMachine/systems/known.ts";
import { shownOf, stockOf, usualOf } from "../src/page/newMachine/systems/offers.ts";
import { containerOptions, virtualMachineOptions } from "../src/page/newMachine/systems/starting.ts";
import type { Storage } from "../src/page/proxmox/cluster.ts";
import { settings } from "../src/page/proxmox/configuration/settings.ts";
import { remoteFile } from "../src/page/proxmox/storages.ts";
import type { Volume } from "../src/page/proxmox/volumes.ts";

test("a system is told from the name of its file", () => {
  const say = (file: string) => { const system = systemIn(file); return [titleOf(system), system.guest, system.hardware, system.edition ?? "", system.memory ?? ""].join("|").replace(/\|+$/, ""); };
  assert.equal(say("debian-13-standard_13.6-1_amd64.tar.zst"), "Debian 13|l26|virtIO");
  assert.equal(say("debian-13.6.0-amd64-netinst.iso"), "Debian 13.6|l26|virtIO|Réseau");
  assert.equal(say("ubuntu-22.04.5-desktop-amd64.iso"), "Ubuntu 22.04.5|l26|virtIO|Bureau|4096");
  assert.equal(say("Win11_25H2_French_x64.iso"), "Windows 11|win11|ordinary|25H2|4096");
  assert.equal(say("fr-fr_windows_server_2022_x64_dvd.iso"), "Windows Server 2022|win11|ordinary||4096");
  assert.equal(say("26100.1742.240906-0331.ge_release_svc_refresh_SERVER_EVAL_x64FRE_en-us.iso"), "Windows Server 2025|win11|ordinary||4096");
  assert.equal(say("virtio-win-0.1.285.iso"), "virtio-win-0.1.285.iso|l26|virtIO");
  assert.equal(say("TrueNAS-13.0-U6.iso"), "TrueNAS 13.0|other|virtIO||8192");
  assert.equal(say("CentOS-Stream-10-latest-x86_64-dvd1.iso"), "CentOS Stream 10|l26|virtIO|DVD");
  assert.equal(say("inconnu.iso"), "inconnu.iso|l26|virtIO");
  assert.equal(systemIn("debian-13-turnkey-snipe-it_19.1.1-1_amd64.tar.zst").application?.name, "Snipe-IT");
  const two = ["ubuntu-24.04.3-desktop-amd64.iso", "ubuntu-24.04.3-live-server-amd64.iso"].map(systemIn);
  assert.deepEqual([versionOf(two[0]!), nuanceOf(two[0]!, two), nuanceOf(two[1]!, two)], ["24.04", "Bureau", "Serveur"]);
});

const storage: Storage = { id: "aris/local-lvm", name: "local-lvm", node: "aris", isShared: false, usage: { used: 0, total: 50 * 1024 ** 3 }, accepts: ["images", "rootdir"], plugin: "lvmthin" }, files: Storage = { ...storage, id: "aris/local", name: "local", accepts: ["iso", "vztmpl"] };
const volume = (id: string, content: string, createdAt = 0): Volume => ({ id, content, createdAt, format: "", size: 1, used: undefined, machine: undefined, notes: "", isProtected: false, check: undefined, isEncrypted: false });

test("the host offers what it has first, then what it can fetch", () => {
  const stock = stockOf("aris", { files: [volume("local:vztmpl/alpine-3.24-default_20260612_amd64.tar.xz", "vztmpl"), volume("local:iso/virtio-win-0.1.285.iso", "iso"), volume("local:iso/virtio-win-0.1.96.iso", "iso")], catalogue: { value: ["debian-12-standard_12.12-1_amd64.tar.zst", "debian-13-standard_13.6-1_amd64.tar.zst", "alpine-3.24-default_20260612_amd64.tar.xz"].map(id => ({ id, words: "" })) }, storages: [storage, files] });
  assert.equal(stock.drivers, "local:iso/virtio-win-0.1.285.iso");
  assert.deepEqual(shownOf(stock.shelves.container, 7, []).map(({ id }) => id), ["local:vztmpl/alpine-3.24-default_20260612_amd64.tar.xz", "local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst"]);
  // What is there already rather than a download.
  assert.equal(titleOf(usualOf(stock.shelves.container)!.system), "Alpine 3.24");
  assert.equal(stockOf("aris", { files: [], catalogue: { value: [] }, storages: [storage] }).obstacle, "Aucun stockage n’accepte de modèles de conteneur");
});

test("a container is asked for whole, and only once nothing is lacking", async () => {
  const draft = new Draft(), supplies = { storage, bridge: "vmbr0", isInCluster: false, drivers: undefined };
  assert.equal(draft.lack([])?.is, "system");
  draft.learn({ node: "aris", number: "101" });
  draft.begin({ is: "stored", volume: "local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst" }, containerOptions(systemIn("debian-13-standard_13.6-1_amd64.tar.zst"), supplies));
  assert.equal(draft.lack([])?.is, "name");
  draft.file.set(settings.name("container"), "web");
  assert.deepEqual(draft.lack([{ ...draft.machine, name: "autre" }]), { is: "number", flaw: "Pris par autre" });
  draft.learn({ password: "abc" });
  assert.equal(draft.lack([])?.is, "longerPassword");
  draft.learn({ password: "" });
  assert.deepEqual(await draft.order([]), {
    cmode: "shell", cores: "1", features: "nesting=1", hostname: "web", net0: "name=eth0,bridge=vmbr0,firewall=1,ip=dhcp", onboot: "1", rootfs: "local-lvm:8", timezone: "host", vmid: "101", start: "1", ostemplate: "local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst", unprivileged: "1",
  });
  draft.file.edit(configuration => configuration.withOption("cmode", undefined));
  assert.equal(draft.lack([])?.is, "access");
  // What the person has set stays when another system is chosen, and the name goes along to the other kind.
  draft.file.set(settings.cores, 4);
  draft.begin({ is: "stored", volume: "local:vztmpl/x" }, containerOptions({ ...systemIn("x"), memory: 1024 }, supplies));
  assert.deepEqual([draft.file.configuration.get(settings.cores), draft.file.configuration.get(settings.memory)], [4, 1024 ** 3]);
  draft.change("virtualMachine");
  assert.equal(draft.name, "web");
});

test("Windows gets what its installer wants", () => {
  const windows = systemIn("Win11_25H2_French_x64.iso"), supplies = { storage, bridge: "vmbr0", isInCluster: false, drivers: undefined }, { options } = virtualMachineOptions(windows, supplies, "local:iso/w.iso");
  assert.deepEqual([options.bios, options.machine, options.ostype, options.sata0, options.ide2, options.net0, options.efidisk0, options.tpmstate0, options.boot], ["ovmf", "q35", "win11", "local-lvm:50,discard=on", "local:iso/w.iso,media=cdrom", "e1000e,bridge=vmbr0,firewall=1", "local-lvm:1,efitype=4m,pre-enrolled-keys=1", "local-lvm:1,version=v2.0", "order=sata0;ide2;net0"]);
  const eased = virtualMachineOptions(windows, { ...supplies, drivers: "local:iso/virtio-win.iso" }, "local:iso/w.iso").options;
  assert.deepEqual([eased.scsi0, eased.ide0, eased.net0], ["local-lvm:50,discard=on,iothread=1", "local:iso/virtio-win.iso,media=cdrom", "virtio,bridge=vmbr0,firewall=1"]);
});

test("a password is kept the way Linux keeps one", async () => {
  // `openssl passwd -6 -salt saltstring`
  assert.equal(await encrypted("Hello world!", "saltstring"), "$6$saltstring$svn8UoSVapNtMuq1ukKS4tPQd8iKwSMHWjl/O817G3uBnIFNjnQJuesI68u4OTLiBFdcbYEdFCoEOfaS35inz1");
});

test("names and addresses are taken the way people write them", async () => {
  assert.deepEqual([tidyName(" Mon  blog_été "), newNameFlaw("web-"), newNameFlaw("Mon blog"), newNameFlaw("a$b"), newNameFlaw("x".repeat(64))], ["Mon-blog-ete", "Une lettre ou un chiffre doit suivre", undefined, "Des lettres, des chiffres et des tirets", "63 caractères au plus"]);
  assert.equal(installerAddress("HTTPS://exemple.org/a.iso"), "https://exemple.org/a.iso");
  assert.deepEqual([installerAddress("exemple.org"), addressFlaw("magnet:?xt=1"), addressFlaw("ftp://x.org/a.iso")], [undefined, "Le serveur ne télécharge que par http ou https", "Le serveur ne télécharge que par http ou https"]);
  const read = (address: string, name: string) => readInstaller(address, async address => remoteFile(address, name, 12));
  assert.deepEqual(await read("https://x.org/clonezilla.iso/download", "download"), { value: { address: "https://x.org/clonezilla.iso/download", name: "clonezilla.iso", size: 12, compression: undefined } });
  assert.deepEqual(await read("https://x.org/a.iso.bz2", "a.iso.bz2"), { value: { address: "https://x.org/a.iso.bz2", name: "a.iso", size: 12, compression: "bz2" } });
  assert.deepEqual(await read("https://x.org/page", "page.html"), { failure: "page.html n’est pas un installeur\u00A0: il faut un fichier .iso ou .img" });
});

test("what is typed is found the way people say it", () => {
  const texts = [{ title: "Mémoire", otherNames: ["RAM", "mémoire vive"], name: "memory", owner: "home-lab VM 110" }, { title: "RAM chiffrée", name: "amd-sev" }, { title: "home-lab", name: "VM 110" }, { title: "Démarrer avec le serveur", name: "onboot", keywords: "boot autostart" }, { title: "Cœurs", name: "cores" }];
  const find = (typed: string) => matching(texts, typed, text => text).map(({ item }) => item.title);
  assert.deepEqual(find("ram"), ["Mémoire", "RAM chiffrée"]);
  assert.deepEqual(find("ajouter de la ram"), ["Mémoire"]);
  assert.deepEqual(find("mémoire home"), ["Mémoire"]);
  assert.deepEqual(find("home"), ["home-lab"]);
  assert.deepEqual(find("coeur"), ["Cœurs"]);
  assert.deepEqual(find("onbo"), ["Démarrer avec le serveur"]);
  assert.deepEqual(find("zzz"), []);
  assert.deepEqual(matchOf("serveur", texts[3]!), { missing: 0, closeness: "startOfWord" });
});
