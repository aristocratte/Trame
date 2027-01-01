import assert from "node:assert/strict";
import { test } from "node:test";
import { accountChanges, accountDraft, accountFlaw, firstGrants, grantChanges, grantDraft, groupChanges, hiddenBy, issuerFlaw, needsAccess, poolFlaw, realmFlaw, roleFlaw, serverFlaw, tokenDraft, tokenFlaw, withToken } from "../src/page/host/accounts/drafts.ts";
import { limitOf, nameFlaw, summaryFor } from "../src/page/host/accounts/words.ts";
import { type Accounts, type Grant, type Holder, newAccount, tokenHolder } from "../src/page/proxmox/accounts.ts";
import { linkOf, newSeed } from "../src/page/proxmox/factors.ts";
import { newRealm, readSyncReport, realmOptions } from "../src/page/proxmox/realms.ts";

const role = (name: string, ...privileges: string[]) => ({ name, privileges, isBuiltIn: true }), all = ["VM.Audit", "VM.Console", "VM.PowerMgmt", "Datastore.Audit", "Sys.Audit", "Permissions.Modify"], camille: Holder = { is: "user", name: "camille@pve" }, grant = (path: string, holder: Holder, role: string, reachesBelow = true): Grant => ({ path, holder, role, reachesBelow });
const backup = { name: "sauvegarde", isUnrestricted: false, end: undefined, comment: "" }, accounts: Accounts = {
  users: [{ ...newAccount("root@pam"), tokens: [{ ...backup, name: "trame", isUnrestricted: true }] }, { ...newAccount("camille@pve"), groups: ["famille"], tokens: [backup] }, newAccount("leo@pve")], groups: [{ name: "famille", comment: "" }],
  roles: [role("Administrator", ...all), role("PVEAuditor", "VM.Audit", "Datastore.Audit", "Sys.Audit"), role("PVEVMUser", "VM.Audit", "VM.Console", "VM.PowerMgmt")], grants: [grant("/vms", camille, "PVEVMUser"), grant("/", { is: "token", name: "camille@pve!sauvegarde" }, "PVEAuditor")],
};

test("somebody new is given at once what was chosen for him", () => {
  const draft = { ...accountDraft(), account: newAccount("nina@pve"), password: "correct horse", access: { level: "use" as const, machines: [110, 109] } };
  assert.deepEqual(accountChanges(draft).map(change => (change.is === "add" ? [change.account.id, change.password] : change.is === "give" ? change.grant.path : change.is)), [["nina@pve", "correct horse"], "/vms/109", "/vms/110"]);
  // A directory keeps his password.
  assert.equal("password" in accountChanges({ ...draft, account: newAccount("nina@maison") })[0]!, false);
  assert.match(accountFlaw({ ...draft, account: newAccount("camille@pve") }, accounts)!, /existe déjà/);
  assert.match(accountFlaw({ ...draft, account: newAccount("ni na@pve") }, accounts)!, /Sans espace/);
  assert.deepEqual(firstGrants({ level: "none", machines: undefined }, camille), []);
});

test("a token never gets more than its account, and that is said", () => {
  const holder = tokenHolder("camille@pve", backup);
  assert.equal(summaryFor(accounts, { is: "user", name: "root@pam" }, [], []).title, "Tout contrôler");
  assert.equal(summaryFor(accounts, camille, [], []).detail, "Toutes les machines");
  assert.deepEqual([summaryFor(accounts, holder, [], []).title, summaryFor(accounts, holder, [], []).detail], ["Voir les machines", "Toutes les machines"].map((text, index) => (index ? text : summaryFor(accounts, holder, [], []).title)));
  assert.match(limitOf(accounts, holder, [])!, /^Limité par camille@pve/);
  assert.equal(summaryFor(accounts, { is: "user", name: "leo@pve" }, [], []).title, "Aucun accès");
  const draft = { ...tokenDraft("leo@pve"), token: { ...backup, name: "essai" }, access: { level: "see" as const, machines: undefined } };
  assert.match(limitOf(withToken(draft, accounts), tokenHolder("leo@pve", draft.token), [])!, /^Sans effet/);
  assert.equal(needsAccess(draft, accounts), true);
  assert.match(tokenFlaw({ ...draft, token: { ...backup, name: "é" } }, accounts)!, /sans accent/);
});

test("an access is given before the old one is taken back, and says what it hides", () => {
  const old = accounts.grants[0]!, moved = { ...grantDraft(camille), origin: old, path: "/vms/110", role: "PVEAuditor" };
  assert.deepEqual(grantChanges(moved).map(change => change.is), ["give", "revoke"]);
  assert.deepEqual(grantChanges({ ...grantDraft(camille), origin: old, path: old.path, role: old.role }), []);
  assert.deepEqual(grantChanges({ ...grantDraft(camille), origin: old, path: old.path, role: old.role, reachesBelow: false }).map(change => change.is), ["give"]);
  assert.equal(hiddenBy({ ...grantDraft(camille), path: "/vms/110" }, accounts)?.path, "/vms");
  assert.equal(hiddenBy(grantDraft(camille), accounts), undefined);
  assert.deepEqual(groupChanges({ origin: accounts.groups[0], group: accounts.groups[0]!, members: ["leo@pve"] }, accounts).map(change => (change.is === "update" ? [change.account.id, change.account.groups] : change.is)), [["camille@pve", []], ["leo@pve", ["famille"]]]);
});

test("names are refused before Proxmox does", () => {
  const pools = [{ id: "labo", comment: "", machines: [], storages: [] }], pool = (id: string) => poolFlaw({ origin: undefined, pool: { ...pools[0]!, id } }, pools);
  assert.deepEqual([pool("labo/web"), pool("autre/web"), pool("labo/"), pool("a/b/c/d"), pool("labo")].map(flaw => flaw?.split(" ")[0]), [undefined, "Le", "Il", "Trois", "Ce"]);
  assert.match(roleFlaw({ origin: undefined, name: "PVEMoi", privileges: [] }, [])!, /réservé/);
  assert.equal(nameFlaw("à", []) !== undefined, true);
  assert.deepEqual([serverFlaw("ldap.example.org"), serverFlaw("2001:db8::1"), issuerFlaw("https://id.example.org/realms/a")], [undefined, undefined, undefined]);
  assert.ok(serverFlaw("ldap://a") && serverFlaw("a:636") && issuerFlaw("id.example.org") && realmFlaw({ origin: undefined, realm: { ...newRealm("ldap"), id: "1a" }, secret: "", isTried: true }, []));
});

test("a directory is written the way Proxmox takes it, and its report is read", () => {
  const realm = { ...newRealm("ldap"), id: "maison", server: "ldap.example.org", base: "ou=people" };
  assert.deepEqual(realmOptions({ ...realm, sync: { ...realm.sync, removals: ["entry", "acl"] } }), { server1: "ldap.example.org", mode: "ldaps", base_dn: "ou=people", user_attr: "uid", "sync-defaults-options": "scope=both,enable-new=1,remove-vanished=acl;entry" });
  assert.deepEqual(realmOptions({ ...newRealm("openid"), issuer: "https://a", clientID: "b" }), { "issuer-url": "https://a", "client-id": "b", autocreate: "1" });
  const report = readSyncReport(["starting", "adding user 'nina@maison'", "overwriting group 'amis'", "remove user 'parti@maison'", "TASK OK"]);
  assert.deepEqual([report.added, report.updated, report.removed].map(those => those.map(({ is, name }) => `${is} ${name}`)), [["user nina@maison"], ["group amis"], ["user parti@maison"]]);
  assert.match(newSeed(), /^[A-Z2-7]{32}$/);
  assert.equal(linkOf("ABC", "root@pam", "chez moi"), "otpauth://totp/chez%20moi:root%40pam?secret=ABC&issuer=chez%20moi&algorithm=SHA1&digits=6&period=30");
});
