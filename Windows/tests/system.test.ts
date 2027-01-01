import assert from "node:assert/strict";
import { test } from "node:test";
import { isPlanReady, leftOf, named, type Plan, planFrom, provenByNewDns, type Standing, withDomain } from "../src/page/host/system/order.ts";
import { byConcern, cardPrefixFlaw, domainFlaw, hostsCheck, journalDay, keyFlaw, limitWords, networkFlaw, numberWords, systemState, toneOf, zonesMatching } from "../src/page/host/system/words.ts";
import { addressInHosts, faultsInHosts } from "../src/page/proxmox/hostNames.ts";
import { hostTime, isRestart, readJournalLine } from "../src/page/proxmox/journal.ts";
import { greetingOf, numbersOf, tagColorsOf, wayOf, withGreeting, withNumbers, withTagColors, withWay } from "../src/page/proxmox/serverOptions.ts";
import type { Service } from "../src/page/proxmox/services.ts";

test("a line of the journal says when, who and what", () => {
  const line = readJournalLine("Jan  1 16:41:02 aris pvedaemon[1234]: <root@pam> successful auth: yes");
  assert.deepEqual(line, { day: "Jan  1", time: "16:41:02", program: "pvedaemon", message: "<root@pam> successful auth: yes" });
  assert.equal(journalDay(line), "1er janvier");
  assert.equal(readJournalLine("Dec 27 16:41:02 aris kernel: vmbr0: port 3(veth) entered").program, "kernel");
  assert.deepEqual([readJournalLine("-- Boot 4b1d --"), readJournalLine("-- Reboot --")].map(isRestart), [true, true]);
  assert.deepEqual(["Failed with result 'exit-code'", "connection timed out", "0 errors", "started"].map(message => toneOf({ ...line, message })), ["var(--danger)", "var(--warning)", undefined, undefined]);
  assert.equal(hostTime(Date.UTC(2027, 0, 1, 12) / 1000, "Asia/Tokyo"), "2027-01-01 21:00:00");
});

test("what is broken comes first, and what a lone server does not need worries nobody", () => {
  const service = (id: string, state: Service["state"], startsWithHost = true): Service => ({ id, summary: "", state, startsWithHost }), all = [service("cron", "running"), service("corosync", "stopped"), service("sshd", "stopped"), service("postfix", "failed"), service("pveproxy", "running")];
  assert.deepEqual(byConcern(all, 1).map(({ id }) => id), ["postfix", "sshd", "pveproxy", "cron", "corosync"]);
  assert.deepEqual([systemState(all, 1).text, systemState(all.slice(0, 3), 1).text, systemState(all.slice(0, 2), 1).text, systemState(all.slice(0, 2), 2).text], ["1 service en panne", "1 service à l’arrêt", "Tout tourne", "1 service à l’arrêt"]);
});

test("a hosts file that would lock its owner out is said to", () => {
  const file = "127.0.0.1 localhost\n# a remark\n192.168.1.125 aris.lan aris\n";
  assert.equal(addressInHosts(file, "aris"), "192.168.1.125");
  assert.deepEqual(hostsCheck(file, "aris"), { faults: [], danger: undefined });
  assert.match(hostsCheck(file.replace("192.168.1.125", "127.0.1.1"), "aris").danger ?? "", /pas 127\.0\.1\.1/);
  assert.match(hostsCheck("127.0.0.1 localhost", "aris").danger ?? "", /n’a plus d’adresse/);
  assert.deepEqual(faultsInHosts("nowhere aris\n10.0.0.1\n10.0.0.2 a_b").map(({ line, is }) => [line, is]), [[1, "notAnAddress"], [2, "nameless"], [3, "notAName"]]);
});

test("an option changes alone, and leaves as it came when it is usual again", () => {
  const options = { "next-id": "lower=200,upper=300", "tag-style": "shape=full,color-map=web:2563EB;base:16a34a:ffffff", bwlimit: "restore=102400" };
  assert.deepEqual(numbersOf(options), { first: 200, last: 299 });
  assert.equal(numberWords(options), "De 200 à 299");
  assert.equal("next-id" in withNumbers(options, { first: null, last: null }), false);
  assert.deepEqual(tagColorsOf(options), [{ tag: "web", ground: "2563eb", ink: undefined }, { tag: "base", ground: "16a34a", ink: "ffffff" }]);
  assert.equal(withTagColors(options, [])["tag-style"], "shape=full");
  assert.equal(limitWords(options).length, 1);
  assert.deepEqual([withWay({}, { isSafe: true, network: "10.0.0.0/24" }).migration, withWay({ migration: "type=insecure" }, { isSafe: true, network: "" }).migration, wayOf({ migration: "type=insecure" }).isSafe], ["type=secure,network=10.0.0.0/24", undefined, false]);
  assert.equal(greetingOf(withGreeting({}, "Accès réservé")), "Accès réservé");
});

test("what Proxmox would refuse is said while it is typed", () => {
  assert.deepEqual(["BC:24:11", "bd:24", "BC:2", ""].map(text => !!cardPrefixFlaw(text)), [false, true, true, false]);
  assert.deepEqual(["10.0.0.0/24", "10.0.0.0", "10.0.0/24", "fd00::/64"].map(text => !!networkFlaw(text)), [false, true, true, false]);
  assert.deepEqual(["pve1c-0123456789", "pve1c-", "abc", ""].map(text => !!keyFlaw(text)), [false, true, true, false]);
  assert.deepEqual([domainFlaw("lan"), !!domainFlaw("a_b")], [undefined, true]);
  assert.equal(zonesMatching("Tôronto", ["Europe/Paris"])[0], "America/Toronto");
  assert.equal(zonesMatching("", ["Europe/Paris"])[0], "Europe/Paris");
});

test("an order is ready once every domain can be proved, and is not made twice", () => {
  const standing: Standing = { certificates: [], order: { account: "default", domains: [], digest: "a" }, accounts: [], proofs: [{ id: "ovh", provider: "ovh", secrets: {}, delay: 30 }] };
  const terms = { address: "https://example.org", wantsCustomer: false }, fresh = planFrom(standing), plain: Plan = { ...withDomain(fresh, 0, { name: "pve.example.org" }), request: { ...fresh.request!, contact: "moi@example.org" } };
  assert.deepEqual([isPlanReady(fresh, terms, true), isPlanReady(plain, undefined, true), isPlanReady(plain, terms, false), isPlanReady(plain, terms, true)], [false, false, false, true]);
  assert.equal(isPlanReady(withDomain(plain, 0, { name: "pve.lan" }), terms, true), false);
  assert.equal(isPlanReady(withDomain(plain, 0, { name: "*.example.org" }), terms, true), false);
  const byDns = provenByNewDns(withDomain(plain, 0, { name: "*.example.org" }), 0, standing.proofs), filled = { ...byDns, drafts: byDns.drafts.map(draft => ({ ...draft, provider: "ovh", secrets: { OVH_AK: "x" } })) };
  assert.deepEqual([isPlanReady(byDns, terms, true), isPlanReady(filled, terms, true)], [false, true]);
  const sent = named(filled, standing.proofs);
  assert.deepEqual([sent.drafts[0]?.id, sent.order.domains[0]?.proof], ["ovh-2", "ovh-2"]);
  const left = leftOf(sent, { ...standing, accounts: ["default"], proofs: [...standing.proofs, sent.drafts[0]!], order: { ...standing.order, digest: "b" } });
  assert.deepEqual([left.request, left.drafts.length, left.order.digest], [undefined, 0, "b"]);
});
