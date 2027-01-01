import assert from "node:assert/strict";
import { createHash, randomBytes } from "node:crypto";
import { mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { Door } from "../src/main/servers/door.ts";
import { Library } from "../src/main/servers/library.ts";
import { Refused } from "../src/main/servers/line.ts";
import { uploadOf } from "../src/main/servers/upload.ts";
import { password, replay } from "./replay.ts";

test("a file gets there whole, and says how far it is", async () => {
  const server = await replay(), folder = await mkdtemp(join(tmpdir(), "trame-")), library = await Library.at(join(folder, "servers.json"), { isReady: true, hide: text => text, reveal: text => text });
  await new Door(library, { name: "PC", mark: "0000" }).signIn({ address: `127.0.0.1:${server.port}`, user: "root", realm: "pam", password, accepted: server.fingerprint });
  const api = library.api(library.list()[0]!.id)!, bytes = randomBytes(5_300_000), file = join(folder, "essai.iso"), path = ["nodes", "aris", "storage", "local", "upload"], shares: number[] = [];
  await writeFile(file, bytes);
  const task = await api.send(path, await uploadOf(file, "essai.iso", { content: "iso" }, share => shares.push(share), new AbortController().signal));
  assert.match(String(task), /^UPID:/);
  assert.deepEqual(server.scene.received, [{ content: "iso", filename: "essai.iso", size: String(bytes.length), sha256: createHash("sha256").update(bytes).digest("hex") }]);
  assert.ok(shares.at(-1) === 1 && shares.length > 1 && shares.every((share, index) => share >= (shares[index - 1] ?? 0)), String(shares));
  await assert.rejects(uploadOf(join(folder, "absent.iso"), "absent.iso", {}, () => undefined, new AbortController().signal), Refused);
  api.close();
  await server.close();
  await rm(folder, { recursive: true });
});
