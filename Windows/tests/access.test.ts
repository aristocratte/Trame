import assert from "node:assert/strict";
import { test } from "node:test";
import { meaningOf, usefulRoles } from "../src/page/access/meaning.ts";
import { originOf, placeTitle } from "../src/page/access/places.ts";
import { type Accounts, applied, grantsFor, lockoutBy, newAccount, privilegesOf, reaching, type Role } from "../src/page/proxmox/accounts.ts";

const roles: Role[] = [["Administrator", "VM.Audit,VM.Console,VM.Allocate,Datastore.Audit,Sys.Audit,Permissions.Modify"], ["PVEVMUser", "VM.Audit,VM.Console"], ["PVEAuditor", "VM.Audit,Datastore.Audit,Sys.Audit"], ["NoAccess", ""]].map(([name = "", privileges = ""]) => ({ name, privileges: privileges.split(",").filter(Boolean), isBuiltIn: true }));
const camille = { is: "user" as const, name: "camille@pve" }, famille = { is: "group" as const, name: "famille" }, grant = (path: string, holder: typeof camille | typeof famille | { is: "token"; name: string }, role: string, reachesBelow = true) => ({ path, holder, role, reachesBelow });
const accounts: Accounts = { roles, groups: [{ name: "famille", comment: "" }], users: [newAccount("root@pam"), { ...newAccount("camille@pve"), groups: ["famille"], tokens: [{ name: "script", isUnrestricted: false, end: undefined, comment: "" }] }], grants: [grant("/vms", famille, "PVEAuditor"), grant("/vms/109", camille, "PVEVMUser")] };

test("what a role allows is said in words", () => {
  const say = (name: string, path?: string) => { const { title, detail } = meaningOf(roles.find(role => role.name === name)!, roles, path); return `${title} | ${detail}`; };
  assert.equal(say("Administrator"), "Tout contrôler | Tout, y compris donner des accès");
  assert.equal(say("PVEVMUser"), "Utiliser | Ouvrir la console, voir son état et ses réglages");
  assert.equal(say("NoAccess"), "Aucun accès | Annule tout autre accès à cette machine");
  assert.equal(say("PVEAuditor", "/"), "Voir | Voir les machines, les stockages et le serveur");
  assert.equal(say("PVEVMUser", "/"), "Utiliser les machines | Ouvrir la console, voir son état et ses réglages");
  assert.deepEqual(usefulRoles(roles, "/vms/109").main.map(({ name }) => name), ["PVEAuditor", "PVEVMUser", "Administrator", "NoAccess"]);
  assert.deepEqual([placeTitle("/"), originOf("/storage/local"), originOf("/vms")], ["Tout le serveur", "donné sur le stockage local", "donné sur toutes les machines"]);
});

test("rights come down to a machine, the nearest first", () => {
  assert.deepEqual(reaching([...accounts.grants, grant("/", camille, "Administrator"), grant("/pool/labo", camille, "PVEAuditor"), grant("/", famille, "NoAccess", false)], { id: 109 }, "labo").map(({ path, role }) => `${path} ${role}`), ["/vms/109 PVEVMUser", "/vms PVEAuditor", "/pool/labo PVEAuditor"]);
  assert.deepEqual([...privilegesOf(accounts, camille, "/vms/109")], ["VM.Audit", "VM.Console"]);
  assert.deepEqual([...privilegesOf(accounts, camille, "/vms/100")], ["VM.Audit", "Datastore.Audit", "Sys.Audit"]);
  assert.equal(privilegesOf(accounts, { is: "token", name: "camille@pve!script" }, "/vms/109").size, 0);
  assert.equal(grantsFor(accounts, camille).length, 2);
});

test("nobody shuts himself out without being told", () => {
  const root = { is: "user" as const, name: "root@pam" };
  assert.equal(lockoutBy(accounts, [{ is: "remove", user: "root@pam" }], undefined), "root");
  assert.equal(lockoutBy(accounts, [{ is: "update", account: { ...newAccount("root@pam"), isOn: false } }], root), "ownAccount");
  assert.equal(lockoutBy(accounts, [{ is: "update", account: { ...newAccount("root@pam"), isOn: false } }], undefined), "lastAdministrator");
  assert.equal(lockoutBy(accounts, [{ is: "remove", user: "camille@pve" }], root), undefined);
  const own = { is: "token" as const, name: "camille@pve!script" }, trusted = applied(applied(accounts, { is: "give", grant: grant("/", camille, "Administrator") }), { is: "give", grant: grant("/", own, "Administrator") });
  assert.equal(lockoutBy(trusted, [{ is: "revoke", grant: grant("/", own, "Administrator") }], own), "ownRights");
  assert.equal(lockoutBy(trusted, [{ is: "removeToken", user: "camille@pve", name: "script" }], own), "ownToken");
  assert.deepEqual(applied(trusted, { is: "remove", user: "camille@pve" }).grants.map(({ path }) => path), ["/vms"]);
});
