import assert from "node:assert/strict";
import { test } from "node:test";
import { guess, rangeIn, writeRange } from "../src/page/firewall/address.ts";
import { type Firewall, newRule, noFirewall, type Rule, wall } from "../src/page/proxmox/firewall.ts";
import { SharedUses } from "../src/page/host/firewall/uses.ts";
import { advisedOpening, doorstepOf, type HostWall, lets, openingsFor, openness, passageThrough, raised, ruleFor } from "../src/page/host/firewall/wall.ts";

const home = rangeIn("192.168.1.125/24")!, near = doorstepOf({ source: "192.168.1.20", destination: "192.168.1.125" }, home), far = doorstepOf({ source: "100.90.1.2", destination: "100.90.1.9" }, home), routed = doorstepOf({ source: "10.8.0.4", destination: "192.168.1.125" }, home);
const whole = (rules: Partial<Rule>[] = [], more: Partial<Firewall> = {}): Firewall => ({ ...noFirewall, options: noFirewall.options.with(wall.isOn, true), rules: rules.map((rule, place) => newRule({ ...rule, place })), ...more });
const stands = (own: Firewall, more: Partial<HostWall> = {}): HostWall => ({ whole: own, own: noFirewall, groups: [], localNetwork: home, ...more });

test("the local network always gets into the pages, and nobody else without a rule", () => {
  assert.equal(openness(stands(noFirewall), far), guess.yes);
  assert.equal(openness(stands(whole()), near), guess.yes);
  assert.equal(openness(stands(whole()), far), guess.no);
  // Whoever comes through a router cannot tell which address is seen.
  assert.equal(openness(stands(whole()), routed), guess.unsure);
  assert.equal(lets(stands(whole()), { source: rangeIn("192.168.1.20"), transport: "tcp", port: 443 }), guess.no);
  assert.equal(openness(stands(whole([{ macro: "SSH" }])), far), guess.no);
  assert.equal(openness(stands(whole([{ proto: "tcp", dport: "8000:8100" }])), far), guess.yes);
});

test("rules of the host, sets with a meaning and groups are all looked at, in order", () => {
  const blocked = { ...noFirewall, rules: [newRule({ action: "DROP", source: "192.168.1.20" })] }, set = (name: string, address: string) => ({ name, comment: "", entries: [{ address, isExcluded: false, comment: "" }] });
  assert.equal(openness(stands(whole(), { own: blocked }), near), guess.no);
  assert.equal(openness(stands(whole([], { sets: [set("management", "100.64.0.0/10")] })), far), guess.yes);
  assert.equal(openness(stands(whole([], { sets: [set("blacklist", "192.168.1.20")] })), near), guess.no);
  const group = { name: "maison", comment: "", rules: [newRule({ proto: "tcp", dport: "8006" })] };
  assert.equal(openness(stands(whole([{ direction: "group", action: "maison" }]), { groups: [group] }), far), guess.yes);
  assert.equal(openness(stands(whole([{ direction: "group", action: "maison" }]), { groups: [] }), far), guess.no);
});

test("what is advised is the narrowest opening that lets this computer in", () => {
  assert.equal(advisedOpening(stands(whole()), near).is, "asWritten");
  const opening = advisedOpening(stands(whole()), far);
  assert.equal(opening.is, "tailscale");
  assert.deepEqual([ruleFor(opening)?.source, ruleFor(opening)?.dport, ruleFor(opening)?.action], ["100.64.0.0/10", "22,8006", "ACCEPT"]);
  assert.equal(openness(raised(stands(noFirewall), opening), far), guess.yes);
  assert.deepEqual(openingsFor(stands(whole()), far).map(({ is }) => is), ["thisComputer", "tailscale", "everybody"]);
  // Once it is written, it is not offered again.
  assert.deepEqual(openingsFor(raised(stands(whole()), opening), far).map(({ is }) => is), ["asWritten", "thisComputer", "everybody"]);
  assert.equal(writeRange(far.visitor!), "100.90.1.2");
  assert.equal(routed.visitor, undefined);
  assert.equal(advisedOpening(stands(whole()), routed).is, "everybody");
});

test("the local network is said without a rule, and who uses a name is known", () => {
  assert.deepEqual(passageThrough(stands(whole([{ macro: "SSH" }])), "in").accepted[0], "réseau local");
  const uses = new SharedUses("aris", stands(whole([{ source: "dc/bureau" }, { direction: "group", action: "web" }], { aliases: [{ name: "bureau", address: "192.168.1.42", comment: "" }], sets: [{ name: "amis", comment: "", entries: [{ address: "dc/bureau", isExcluded: false, comment: "" }] }] })), [
    { name: "home-lab", firewall: { ...noFirewall, rules: [newRule({ source: "bureau" })], aliases: [{ name: "bureau", address: "10.0.0.1", comment: "" }] } }, { name: "accueil-web", firewall: { ...noFirewall, rules: [newRule({ source: "bureau" })] } },
  ], true);
  // A name of its own comes first.
  assert.deepEqual(uses.ofName("bureau"), ["l’ensemble amis", "aris", "accueil-web"]);
  assert.deepEqual(uses.ofGroup("web"), ["aris"]);
  assert.equal(uses.warning([]), undefined);
  assert.match(uses.warning(["aris"])!, /dans aris/);
});
