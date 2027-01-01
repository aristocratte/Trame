import assert from "node:assert/strict";
import { test } from "node:test";
import { byImportance, familyWords, restartFor, searchFailure, sourceTitle, sourceWarnings, stepOf, troubleIn } from "../src/page/host/updates/words.ts";
import { compareVersions } from "../src/page/proxmox/debian.ts";
import { familiesOf, flawsIn, newsIn, readChangelog, type Source, type Sources, type Update, waitingKernel } from "../src/page/proxmox/updates.ts";

const update = (name: string, installed: string | undefined, available: string, origin = "Debian"): Update => ({ name, summary: "", origin, installed, available });

test("versions are in the order dpkg puts them in", () => {
  for (const [older, newer] of [["1.0~rc1", "1.0"], ["1.0", "1.0.1"], ["1.9", "1.10"], ["9.9", "1:1.0"], ["1.0-1", "1.0-1+b1"], ["3.0.22-1~deb12u2", "3.0.22-1"], ["6.8.12-9", "6.8.12-10"], ["1.0a", "1.0+"], ["2025b-4", "2025b-4+deb13u1"]]) {
    assert.ok(compareVersions(older!, newer!) < 0, `${older} < ${newer}`);
    assert.ok(compareVersions(newer!, older!) > 0, `${newer} > ${older}`);
  }
  assert.equal(compareVersions("1.02-1", "1.2-1"), 0);
});

test("packages that change together are one thing, named after the one people know", () => {
  const families = familiesOf([update("libsystemd0", "252.1", "252.2"), update("libpam-systemd", "252.1", "252.2"), update("systemd", "252.1", "252.2"), update("proxmox-kernel-6.8.12-9-pve-signed", undefined, "6.8.12-9", "Proxmox"), update("proxmox-kernel-6.8", "6.8.12-4", "6.8.12-9", "Proxmox"), update("curl", "1", "2")]);
  assert.deepEqual(byImportance(families).map(family => [family[0].name, family.length, familyWords(family).title]), [["proxmox-kernel-6.8", 2, "Noyau Linux"], ["systemd", 3, "systemd"], ["curl", 1, "curl"]]);
  assert.equal(stepOf(families.find(([{ name }]) => name === "curl")!), "1 → 2");
  assert.deepEqual(restartFor(families, undefined), { is: "later", kernel: "6.8.12-9" });
  const software = { runningKernel: "6.8.12-4-pve", components: [{ name: "proxmox-kernel-6.8.12-9-pve-signed", version: "6.8.12-9", running: undefined }, { name: "proxmox-kernel-6.8.12-10-pve-signed", version: undefined, running: undefined }] };
  assert.equal(waitingKernel(software), "6.8.12-9-pve");
  assert.deepEqual(restartFor([], software), { is: "awaited", kernel: "6.8.12-9" });
});

test("a changelog is read from what is installed on, with the flaws it closes", () => {
  const text = "Get:1 changelog\nopenssl (3.0.3-1) bookworm; urgency=high\n\n  * Fix out of bounds read\n    in the parser (CVE-2026-1234).\n    - and CVE-2026-1234 again, CVE-2026-99999\n\n -- A <a@example.org>  Mon, 24 Aug 2026 11:08:11 +0200\n\nopenssl (3.0.2-1) bookworm; urgency=medium\n\n  * Two\n\n -- A <a@example.org>  Mon, 3 Aug 2026 11:08:11 +0200\n\nopenssl (3.0.1-1) bookworm; urgency=medium\n\n  * One\n";
  const all = readChangelog(text), news = (installed: string | undefined, available = "3.0.3-1") => newsIn(all, [update("openssl", installed, available)]);
  assert.deepEqual(all[0], { version: "3.0.3-1", date: Date.UTC(2026, 7, 24, 9, 8, 11) / 1000, changes: [{ depth: 0, text: "Fix out of bounds read in the parser (CVE-2026-1234)." }, { depth: 1, text: "and CVE-2026-1234 again, CVE-2026-99999" }] });
  assert.deepEqual(flawsIn(all), ["CVE-2026-1234", "CVE-2026-99999"]);
  assert.deepEqual([news("3.0.1-1").length, news("3.0.2-1+b2").length, news("3.0.3-1", "3.0.3-1+b1").length, news(undefined).length, news("1", "9").length], [2, 1, 0, 1, 1]);
});

test("sources are called what people call them, and what is in the way is said", () => {
  const source = (address: string, kind: string, more: Partial<Source> = {}): Source => ({ file: "a", index: 0, addresses: [address], suites: ["trixie"], components: [kind], isOn: true, origin: undefined, remarks: [], ...more });
  const enterprise = source("https://enterprise.proxmox.com/debian/pve", "pve-enterprise"), test = source("http://download.proxmox.com/debian/pve", "pve-test", { remarks: ["old suite 'bullseye' configured!"] });
  assert.deepEqual([enterprise, test, source("http://download.proxmox.com/debian/ceph-squid", "no-subscription"), source("https://pkgs.tailscale.com/stable/debian", "main"), source("http://deb.debian.org", "main", { origin: "Debian", suites: ["trixie-updates"] })].map(sourceTitle), ["Proxmox VE, avec abonnement", "Proxmox VE, versions d’essai", "Ceph Squid, sans abonnement", "tailscale.com", "Debian, corrections"]);
  assert.deepEqual(sourceWarnings(test), ["bullseye est une ancienne version de Debian", "Des versions qui n’ont pas fini d’être essayées"]);
  const sources = (isOn: boolean): Sources => ({ sources: [{ ...enterprise, isOn }], offers: [{ handle: "enterprise", isOn }], unreadable: [], skipped: [], digest: "" });
  assert.deepEqual([troubleIn(sources(true), false), troubleIn(sources(true), undefined), troubleIn(sources(false), true)], ["subscriptionMissing", undefined, "noProxmox"]);
  assert.equal(searchFailure(["Hit:1", "Err:5 https://enterprise.proxmox.com/debian/pve trixie InRelease", "  401  Unauthorized [IP: 203.0.113.4 443]"]), "enterprise.proxmox.com\u00A0: 401  Unauthorized");
});
