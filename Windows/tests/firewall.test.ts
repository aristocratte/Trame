import assert from "node:assert/strict";
import { test } from "node:test";
import { addressInRule, flawIn, oneAddress, portsInRule, rangeIn } from "../src/page/firewall/address.ts";
import { AddressBook, deciderOf, draftOf, idleRules, inWords, isClosed, newDraft, passageOf, ruleIn, summaryOf, turned, unfolded } from "../src/page/firewall/rules.ts";
import { matchingServices, serviceNamed, serviceOn, usualServices } from "../src/page/firewall/services.ts";
import { Configuration } from "../src/page/proxmox/configuration/configuration.ts";
import { changed, newRule, noFirewall, readLogLine, wall } from "../src/page/proxmox/firewall.ts";

const on = (options: Record<string, string> = {}) => new Configuration({ enable: "1", ...options });

test("addresses are sent the way Proxmox writes them, or not at all", () => {
  assert.equal(addressInRule(" 192.168.1.155/24 "), "192.168.1.0/24");
  assert.equal(addressInRule("10.0.0.1 - 10.0.0.9"), "10.0.0.1-10.0.0.9");
  assert.equal(addressInRule("10.0.0.1,10.0.0.2"), "10.0.0.1,10.0.0.2");
  assert.equal(addressInRule("+maison"), "+maison");
  assert.deepEqual(["2001:DB8:0:0:0:0:0:1", "::", "fe80::1:0:0:1", "2001:db8::/32", "::ffff:1.2.3.4"].map(oneAddress), ["2001:db8::1", "::", "fe80::1:0:0:1", "2001:db8::/32", "::ffff:102:304"]);
  for (const text of ["", "1.2.3", "1.2.3.256", "01.2.3.4", "10.0.0.9-10.0.0.1", "10.0.0.1,::1", "1.2.3.4/33", "a b"]) assert.ok(flawIn(() => addressInRule(text)), text);
  assert.equal(portsInRule("80, 443,8000-8100"), "80,443,8000:8100");
  for (const text of ["80,", "70000", "9:1", "A"]) assert.ok(flawIn(() => portsInRule(text)), text);
});

test("a rule is said the way people would", () => {
  const say = (rule: Parameters<typeof newRule>[0]) => inWords(newRule(rule));
  assert.equal(say({ macro: "SSH", source: "192.168.1.0/24" }), "Accepter SSH depuis 192.168.1.0/24");
  assert.equal(say({ macro: "Ping" }), "Accepter le ping depuis partout");
  assert.equal(say({ proto: "tcp", dport: "80,443", action: "DROP", source: "10.0.0.1-10.0.0.9" }), "Ignorer TCP 80 et 443 depuis 10.0.0.1 à 10.0.0.9");
  assert.equal(say({ direction: "out", dest: "+dc/maison" }), "Accepter tout vers maison");
  assert.equal(say({ direction: "group", action: "web" }), "Appliquer le groupe web");
});

test("what gets through is read in the order the rules are tried", () => {
  const firewall = { ...noFirewall, options: on(), rules: [newRule({ macro: "SSH" }), newRule({ place: 1, macro: "Ping" }), newRule({ place: 2, action: "DROP" }), newRule({ place: 3, macro: "HTTP" })] };
  assert.equal(summaryOf(passageOf("in", firewall), 1), "SSH et 1 autre");
  assert.equal(summaryOf(passageOf("out", { ...noFirewall, options: on(), rules: [newRule({ direction: "out", dest: "+jeux", action: "REJECT" })] }), 3), "Tout sauf jeux");
  assert.deepEqual([...idleRules(firewall)], [3]);
  assert.equal(isClosed(firewall), false);
  assert.equal(isClosed({ ...firewall, rules: [] }), true);
  assert.equal(isClosed({ ...firewall, rules: [], options: on({ policy_in: "ACCEPT" }) }), false);
});

test("a draft is a rule only once it makes sense, and loses nothing", () => {
  const rule = newRule({ place: 2, proto: "udp", dport: "53", sport: "1024:65535", iface: "net0", log: "info", comment: "DNS" });
  assert.deepEqual(JSON.parse(JSON.stringify(ruleIn(draftOf(rule)))), JSON.parse(JSON.stringify(rule)));
  assert.equal(ruleIn({ ...newDraft(), source: "" }), undefined);
  assert.equal(ruleIn({ ...newDraft({ is: "own" }), ports: "8080" })?.dport, "8080");
  assert.deepEqual([turned({ ...newDraft(), source: "1.1.1.1" }, "out").destination, turned({ ...newDraft(), verdict: "REJECT" }, "forward").verdict], ["1.1.1.1", "DROP"]);
});

test("the rule that decided is found, by way of names and groups", () => {
  const book = new AddressBook({ aliases: [{ name: "bureau", address: "192.168.1.42", comment: "" }], sets: [] }, { aliases: [], sets: [{ name: "maison", comment: "", entries: [{ address: "192.168.1.0/24", isExcluded: false, comment: "" }, { address: "192.168.1.9", isExcluded: true, comment: "" }] }] });
  const rules = [newRule({ macro: "SSH", source: "bureau" }), newRule({ place: 1, direction: "group", action: "web" }), newRule({ place: 2, macro: "SSH", source: "+dc/maison", action: "DROP" })], tried = unfolded(rules, "in", [{ name: "web", comment: "", rules: [newRule({ proto: "tcp", dport: "80" })] }]);
  const from = (source: string, port: number) => deciderOf(tried, { source: rangeIn(source), transport: "tcp", port }, book);
  assert.equal(from("192.168.1.42", 22)?.source, "bureau");
  assert.equal(from("10.0.0.1", 80)?.dport, "80");
  assert.equal(from("192.168.1.10", 22)?.action, "DROP");
  assert.equal(from("192.168.1.9", 22), undefined);
  assert.deepEqual([book.spelled("maison"), book.spelled("+maison"), book.spelled("guest/bureau")], ["maison", "+dc/maison", "bureau"]);
  assert.deepEqual(book.missingIn(newRule({ source: "+parti" })), ["parti"]);
});

test("services are found by name, by use and by port", () => {
  assert.equal(matchingServices([...usualServices, serviceNamed("MySQL")], "3306")[0]?.name, "MySQL");
  assert.equal(matchingServices(usualServices, "http")[0]?.name, "HTTP");
  assert.equal(matchingServices(usualServices, "chiffres")[0]?.name, "HTTPS");
  assert.equal(serviceOn("tcp", 22)?.name, "SSH");
  assert.equal(serviceOn("tcp", 8080), undefined);
});

test("changes do what Proxmox does, and a journal is read", () => {
  const rules = ["A", "B", "C"].map((comment, place) => newRule({ place, comment })), names = (change: Parameters<typeof changed>[1]) => changed({ ...noFirewall, rules }, change).rules.map(({ comment, place }) => `${comment}${place}`).join(" ");
  assert.equal(names({ is: "moveRule", from: 0, to: 2 }), "B0 C1 A2");
  assert.equal(names({ is: "addRule", rule: newRule({ comment: "N" }) }), "N0 A1 B2 C3");
  assert.equal(names({ is: "removeRule", place: 1 }), "A0 C1");
  const entry = readLogLine(7, "109 6 veth109i0-IN 31/Dec/2026:14:39:51 +0100 policy DROP: IN=fwbr109i0 OUT=fwbr109i0 SRC=192.168.1.20 DST=192.168.1.74 LEN=60 PROTO=TCP SPT=51234 DPT=22 SEQ=1 [SRC=1.1.1.1 ]");
  assert.deepEqual(entry, { line: 7, at: Date.UTC(2026, 11, 31, 13, 39, 51) / 1000, chain: "veth109i0-IN", action: "DROP", isByPolicy: true, source: "192.168.1.20", destination: "192.168.1.74", transport: "tcp", port: 22 });
  assert.equal(readLogLine(1, "0 5 - 31/Dec/2026:14:39:51 +0100 starting pvefw logger"), undefined);
  assert.deepEqual(new Configuration({ log_ratelimit: "enable=1,rate=2/m,burst=9" }).get(wall.logLimit), { isOn: true, lines: 2, unit: "minute", burst: 9 });
});
