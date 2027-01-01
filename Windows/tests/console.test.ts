import assert from "node:assert/strict";
import { mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { type Console, openConsole } from "../src/main/servers/console.ts";
import { Door } from "../src/main/servers/door.ts";
import { Library } from "../src/main/servers/library.ts";
import { Refused } from "../src/main/servers/line.ts";
import { password, type Replay, replay } from "./replay.ts";

let server: Replay, library: Library, folder: string, id: string;
before(async () => {
  [server, folder] = [await replay(), await mkdtemp(join(tmpdir(), "trame-"))];
  library = await Library.at(join(folder, "servers.json"), { isReady: true, hide: text => text, reveal: text => text });
  const step = await new Door(library, { name: "PC", mark: "0000" }).signIn({ address: `127.0.0.1:${server.port}`, user: "root", realm: "pam", password, accepted: server.fingerprint });
  assert.equal(step.kind, "in");
  id = library.list()[0]!.id;
});
after(async () => {
  library.api(id)?.close();
  await server.close();
  await rm(folder, { recursive: true });
});

/** All it says, until something is there. */
function listening(console: Console): { until: (wanted: string) => Promise<void>; text: () => string; over: Promise<unknown>; size: () => number } {
  let text = "", size = 0, wake = () => {}, end: (reason: unknown) => void = () => {};
  const over = new Promise(resolve => (end = resolve));
  console.listen(bytes => ((text += bytes.toString()), (size += bytes.length), console.acknowledge(bytes.length), wake()), reason => end(reason));
  return { text: () => text, size: () => size, over, until: async wanted => { while (!text.includes(wanted)) await new Promise<void>(resolve => (wake = resolve)); } };
}

test("a terminal opens, says what was there first, and takes what is typed", async () => {
  const console = await openConsole(library.root(id), { is: "terminal", path: ["nodes", "aris", "lxc", "109"] }), ear = listening(console);
  await ear.until("# ");
  assert.match(ear.text(), /^Linux labo-intranet-dev/);
  console.resize(120, 40);
  console.resize(0, 0);
  console.send(Buffer.from("é ls\r"));
  await ear.until("command not found");
  assert.deepEqual(server.consoles.heard.splice(0), ["1:120:40:", "é ls\r"]);
  console.send(Buffer.from("flot\r"));
  await ear.until("399 ");
  assert.ok(ear.size() > 400 * 16_384);
  console.send(Buffer.from("exit\r"));
  assert.equal(await ear.over, undefined);
});

test("a screen speaks first, with the eight letters that open it", async () => {
  const console = await openConsole(library.root(id), { is: "screen", path: ["nodes", "aris", "qemu", "110"] }), ear = listening(console);
  await ear.until("RFB 003.008\n");
  assert.equal(console.password.length, 8);
  console.close();
  await ear.over;
});

test("what cannot be opened says why", async () => {
  await library.api(id)!.call("POST", ["nodes", "aris", "lxc", "108", "status", "stop"]);
  await new Promise(resolve => setTimeout(resolve, 1_000));
  await assert.rejects(openConsole(library.root(id), { is: "terminal", path: ["nodes", "aris", "lxc", "108"] }), /éteinte/);
  await assert.rejects(openConsole(library.root(id), { is: "shell", node: "aris", program: "login" }), (error: unknown) => error instanceof Refused && error.refusal.kind === "rootOnly");
  assert.deepEqual(await library.root(id).enter(password), { kind: "in" });
  const ear = listening(await openConsole(library.root(id), { is: "shell", node: "aris", program: "login" }));
  await ear.until("root@aris");
});
