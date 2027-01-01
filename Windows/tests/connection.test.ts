import assert from "node:assert/strict";
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, before, beforeEach, describe, test } from "node:test";
import type { SignIn } from "../src/bridge.ts";
import { displayName, parseAddress } from "../src/main/servers/address.ts";
import { open } from "../src/main/servers/api.ts";
import { tokenName } from "../src/main/servers/computer.ts";
import { Door } from "../src/main/servers/door.ts";
import { Library, type Vault } from "../src/main/servers/library.ts";
import { Refused } from "../src/main/servers/line.ts";
import { code, password, type Replay, replay } from "./replay.ts";

const vault: Vault = { isReady: true, hide: text => Buffer.from(text).toString("base64"), reveal: hidden => Buffer.from(hidden, "base64").toString() };
const computer = { name: "PC d’Aris", mark: "7c1e" };

describe("an address, whatever is pasted", () => {
  for (const [typed, read] of Object.entries({
    "192.168.1.10": "192.168.1.10", " pve.lan:8006 ": "pve.lan", "https://PVE.lan:8443/#v1:0": "pve.lan:8443", "[fd00::1]": "fd00::1", "fd00::1": "fd00::1", "[fd00::1]:9000": "[fd00::1]:9000",
    "": undefined, "192.168.1": undefined, "192.168.1.300": undefined, "pve lan": undefined, "pve.lan:0": undefined, "pve.lan:99999": undefined, "a:b:c": undefined,
  })) test(JSON.stringify(typed), () => assert.equal(parseAddress(typed) && displayName(parseAddress(typed)!), read));
});

test("the token carries the name of this computer, in 64 characters", () => {
  assert.equal(tokenName(computer, "root@pam"), "trame-pc-d-aris-7c1e");
  const long = tokenName({ name: "x".repeat(80), mark: "7c1e" }, "quelquun@maison");
  assert.equal(`quelquun@maison!${long}`.length, 64);
});

describe("what Proxmox refuses, in its words", () => {
  const refusal = (status: number, body: unknown) => {
    try {
      open(status, typeof body === "string" ? body : JSON.stringify(body));
    } catch (error) {
      if (error instanceof Refused) return error.refusal;
    }
    return undefined;
  };
  test("its message, and what is wrong with each field", () =>
    assert.deepEqual(refusal(200, { success: 0, status: 400, message: "Parameter verification failed.\n", errors: { memory: "too small" } }), { kind: "rejected", message: "Parameter verification failed.\nmemory: too small" }));
  test("a right that is missing", () => assert.equal(refusal(200, { success: 0, status: 403, message: "Permission check failed (/, Sys.Audit)" })?.kind, "forbidden"));
  test("what only root may do", () => assert.equal(refusal(200, { success: 0, status: 403, message: "only root can set 'hookscript' config" })?.kind, "rootOnly"));
  test("a token that is gone", () => assert.equal(refusal(401, "")?.kind, "signIn"));
  test("something else than Proxmox", () => assert.equal(refusal(200, "<html>")?.kind, "stranger"));
});

describe("the way into a server", () => {
  let server: Replay, folder: string, library: Library, door: Door, form: SignIn;
  before(async () => void (server = await replay()));
  after(() => server.close());
  beforeEach(async () => {
    folder = await mkdtemp(join(tmpdir(), "trame-"));
    library = await Library.at(join(folder, "servers.json"), vault);
    door = new Door(library, computer);
    form = { address: `127.0.0.1:${server.port}`, user: "root", realm: "pam", password };
    server.seen.length = 0;
    server.tokens.clear();
  });
  const signedIn = async () => {
    const step = await door.signIn({ ...form, accepted: server.fingerprint });
    assert.equal(step.kind, "in", JSON.stringify(step));
    return library.list()[0]!;
  };

  test("nothing is sent before somebody has accepted the certificate", async () => {
    const step = await door.signIn(form);
    assert.equal(step.kind, "certificate");
    assert.equal(step.kind === "certificate" && step.certificate.fingerprint, server.fingerprint);
    assert.equal(step.kind === "certificate" && step.certificate.commonName, "aris.lan");
    assert.deepEqual(step.kind === "certificate" && step.realms.map(({ id }) => id), ["pam", "pve", "maison"]);
    assert.deepEqual(server.seen.map(({ path }) => path), ["/access/domains"]);
  });

  test("another certificate than the one accepted is asked about again", async () => {
    assert.equal((await door.signIn({ ...form, accepted: "00:11" })).kind, "certificate");
    assert.ok(server.seen.every(({ body }) => !body.includes("password")));
  });

  test("a password becomes a token, and is not kept", async () => {
    const known = await signedIn(), file = await readFile(join(folder, "servers.json"), "utf8"), [secret = ""] = server.tokens.values();
    assert.deepEqual({ ...known, id: "" }, { id: "", name: "aris", address: `127.0.0.1:${server.port}`, user: "root@pam", token: known.token });
    assert.deepEqual([...server.tokens.keys()], ["root@pam!trame-pc-d-aris-7c1e"]);
    assert.ok(!file.includes(password) && !file.includes(secret));
    assert.ok(Array.isArray(await library.api(known.id)?.call("GET", ["cluster", "resources"])));
    library.api(known.id)?.close();
  });

  test("it is found again at the next start, and not asked twice", async () => {
    await signedIn();
    const later = await Library.at(join(folder, "servers.json"), vault);
    assert.equal(later.list()[0]?.name, "aris");
    assert.equal((await new Door(later, computer).signIn(form)).kind, "known");
  });

  test("one that no longer lets this computer in takes its place again", async () => {
    const known = await signedIn();
    await library.rename(known.id, "maison");
    server.tokens.clear();
    await assert.rejects(library.api(known.id)!.call("GET", ["cluster", "resources"]), (error: unknown) => error instanceof Refused && error.refusal.kind === "signIn");
    const step = await door.signIn({ ...form, accepted: server.fingerprint, again: known.id });
    assert.deepEqual([step.kind, library.list().map(({ id, name }) => [id, name])], ["in", [[known.id, "maison"]]]);
    assert.ok(Array.isArray(await library.api(known.id)!.call("GET", ["cluster", "resources"])));
    await library.forget(known.id);
    assert.deepEqual([library.list(), [...server.tokens]], [[], []]);
  });

  test("a wrong password", async () => {
    const step = await door.signIn({ ...form, password: "autre", accepted: server.fingerprint });
    assert.deepEqual(step, { kind: "refused", refusal: { kind: "signIn" } });
    assert.deepEqual(library.list(), []);
  });

  test("six digits, and again when they are wrong", async () => {
    const step = await door.signIn({ ...form, user: "aris@maison", accepted: server.fingerprint });
    assert.equal(step.kind, "code");
    const attempt = step.kind === "code" ? step.attempt : "";
    assert.deepEqual(await door.confirm(attempt, "000000"), { kind: "refused", refusal: { kind: "signIn" } });
    assert.equal((await door.confirm(attempt, "123 456")).kind, "in");
    assert.equal(code, "123456");
  });

  test("a realm it does not have, and an address nobody is at", async () => {
    assert.equal((await door.signIn({ ...form, realm: "bureau", accepted: server.fingerprint })).kind, "flaw");
    assert.equal((await door.signIn({ ...form, address: "192.168" })).kind, "flaw");
    const silent = await door.signIn({ ...form, address: "127.0.0.1:1" });
    assert.deepEqual(silent, { kind: "refused", refusal: { kind: "unreachable", message: "Rien n’écoute à ce port." } });
  });

  test("somebody else at the same address is told nothing", async () => {
    const first = await replay(), address = `127.0.0.1:${first.port}`;
    assert.equal((await door.signIn({ ...form, address, accepted: first.fingerprint })).kind, "in");
    await first.close();
    const other = await replay(first.port);
    await assert.rejects(library.api(library.list()[0]!.id)!.call("GET", ["cluster", "resources"]), (error: unknown) => error instanceof Refused && error.refusal.kind === "certificate");
    assert.deepEqual(other.seen, []);
    await other.close();
  });

  test("forgotten, it keeps no token", async () => {
    await library.forget((await signedIn()).id);
    assert.deepEqual([library.list(), server.tokens.size], [[], 0]);
  });

  test("a list nobody can read is put aside", async () => {
    await writeFile(join(folder, "servers.json"), "{");
    assert.deepEqual((await Library.at(join(folder, "servers.json"), vault)).list(), []);
    assert.equal(await readFile(join(folder, "servers.json.illisible"), "utf8"), "{");
    await rm(folder, { recursive: true });
  });
});
