import assert from "node:assert/strict";
import { test } from "node:test";

// The page asks the computer for its keyboard as soon as it is read: here there is none.
Object.defineProperty(globalThis, "navigator", { value: {}, configurable: true });
const { american, combinations, keyFor } = await import("../src/page/consoles/keyboard.ts"), { CursorLine, SilenceWatch } = await import("../src/page/consoles/silence.ts");

test("a letter is made with the key that writes it over there", () => {
  const press = (letter: string) => { const { keysym, stroke } = keyFor(letter, american); return [keysym.toString(16), stroke?.code, stroke?.shift]; };
  assert.deepEqual(press("a"), ["61", "KeyA", false]);
  assert.deepEqual(press("M"), ["4d", "KeyM", true]);
  assert.deepEqual(press("?"), ["3f", "Slash", true]);
  assert.deepEqual(press(":"), ["3a", "Semicolon", true]);
  assert.deepEqual(press("\n"), ["ff0d", "Enter", false]);
  assert.deepEqual(press("é"), ["e9", undefined, undefined]);
  assert.deepEqual(press("€"), ["10020ac", undefined, undefined]);
  assert.ok([..."abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789`~!@#$%^&*()-_=+[{]}\\|;:'\",<.>/? "].every(letter => keyFor(letter, american).stroke));
  assert.equal(combinations[2]?.[5]?.title, "Ctrl Alt F6");
});

test("a prompt is told from orders", () => {
  const isEmpty = (text: string) => { const line = new CursorLine(); line.read(new TextEncoder().encode(text)); return line.isEmpty; };
  assert.equal(isEmpty(""), true);
  assert.equal(isEmpty("home-lab login: "), false);
  assert.equal(isEmpty("bonjour\r\n"), true);
  assert.equal(isEmpty("\x1b]0;titre\x07\x1b[2J\x1b[H"), true);
  assert.equal(isEmpty("\x1b]0;titre\x1b\\\x1b[1;32m#\x1b[0m"), false);
  assert.equal(isEmpty("\x1b(B"), true);
});

test("a terminal that says nothing is told from one that waits", async () => {
  const wait = (time: number) => new Promise(resolve => setTimeout(resolve, time)), bytes = (text: string) => new TextEncoder().encode(text);
  const mute = new SilenceWatch(10);
  mute.begin();
  await wait(25);
  assert.equal(mute.depth.get(), "waitingForReturn");
  mute.type();
  assert.equal(mute.depth.get(), "none");
  await wait(50);
  assert.equal(mute.depth.get(), "deaf");
  const alive = new SilenceWatch(10);
  alive.begin();
  alive.hear(bytes("login: "));
  await wait(25);
  assert.equal(alive.depth.get(), "none");
});
