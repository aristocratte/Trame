import { BrowserWindow, ipcMain, nativeTheme, shell, type WebContents } from "electron";
import * as v from "valibot";
import type { Answer, Place, Refusal } from "../bridge.ts";
import { type Console, openConsole } from "./servers/console.ts";
import { uploadOf } from "./servers/upload.ts";
import type { Door } from "./servers/door.ts";
import type { Library } from "./servers/library.ts";
import { Refused } from "./servers/line.ts";
import { notify } from "./notify.ts";
import { type ConsoleWindows, samePlace } from "./windows.ts";

const Form = v.object({ address: v.string(), user: v.string(), realm: v.string(), password: v.string(), accepted: v.optional(v.string()), again: v.optional(v.string()) });
/** A name in the address of a request: never a way up. */
const Segment = v.pipe(v.string(), v.nonEmpty(), v.check(part => part !== "." && part !== ".."));
const Path = v.pipe(v.array(Segment), v.nonEmpty());
const Call = v.tuple([v.string(), v.picklist(["GET", "POST", "PUT", "DELETE"]), Path, v.optional(v.record(v.string(), v.union([v.string(), v.array(v.string())])))]);
const Target = v.variant("is", [v.object({ is: v.picklist(["terminal", "screen"]), path: Path }), v.object({ is: v.literal("shell"), node: Segment, program: v.picklist(["login", "upgrade"]) })]);
const Place = v.object({ server: v.string(), machine: v.number() });

/** Answers what the pages ask for: see `Bridge`. Whatever they send is checked here. */
export function answerPages(library: Library, door: Door, windows: ConsoleWindows): void {
  // Only our own windows, and nothing one of them might have been led to.
  const isOurs = (page: WebContents, frame: unknown) => BrowserWindow.fromWebContents(page) !== null && frame === page.mainFrame;
  const handle = <Shape extends v.GenericSchema<unknown, unknown>>(name: string, shape: Shape, answer: (args: v.InferOutput<Shape>, page: WebContents) => unknown) =>
    ipcMain.handle(name, (event, ...args) => {
      if (!isOurs(event.sender, event.senderFrame)) throw new Error("unknown page");
      return answer(v.parse(shape, args), event.sender);
    });
  const asked = async <Value extends object>(ask: () => Promise<Value>): Promise<({ ok: true } & Value) | { ok: false; refusal: Refusal }> => {
    try {
      return { ok: true, ...(await ask()) };
    } catch (error) {
      if (error instanceof Refused) return { ok: false, refusal: error.refusal };
      throw error;
    }
  };
  const told = <Value>(ask: () => Promise<Value>) => asked(async () => ({ data: await ask() }));
  handle("setAppearance", v.tuple([v.picklist(["system", "dark", "light"])]), ([appearance]) => void (nativeTheme.themeSource = appearance));
  handle("notify", v.tuple([v.pipe(v.string(), v.maxLength(200)), v.pipe(v.string(), v.maxLength(1_000)), v.boolean()]), ([title, body, silent], page) => notify({ title, body, silent }, BrowserWindow.fromWebContents(page)!));
  handle("servers", v.tuple([]), () => library.list());
  handle("signIn", v.tuple([Form]), ([form]) => door.signIn(form as Parameters<Door["signIn"]>[0]));
  handle("confirm", v.tuple([v.string(), v.string()]), ([attempt, code]) => door.confirm(attempt, code));
  handle("forget", v.tuple([v.string()]), async ([server]) => {
    windows.close(place => place.server === server);
    await library.forget(server);
  });
  handle("rename", v.tuple([v.string(), v.pipe(v.string(), v.trim(), v.nonEmpty())]), ([server, name]) => library.rename(server, name));
  handle("enterAsRoot", v.tuple([v.string(), v.string()]), ([server, password]) => library.root(server).enter(password));
  handle("confirmRoot", v.tuple([v.string(), v.string()]), ([server, code]) => library.root(server).confirm(code));
  handle("leaveRoot", v.tuple([v.string()]), ([server]) => library.root(server).leave());
  // A note comes from the server: it may lead to a page, not start something on this computer.
  handle("openLink", v.tuple([v.pipe(v.string(), v.url(), v.regex(/^(https?|mailto):/i))]), ([address]) => shell.openExternal(address));
  handle("call", Call, async ([server, method, path, parameters]): Promise<Answer> => (library.api(server) ? asked(() => library.root(server).letIn(as => as.ask(method, path, parameters))) : { ok: false, refusal: { kind: "signIn" } }));
  handle("callAsRoot", Call, async ([server, method, path, parameters]): Promise<Answer> => (library.api(server) ? asked(() => library.root(server).only(`/${path.join("/")}: not available with API token`, as => as.ask(method, path, parameters))) : { ok: false, refusal: { kind: "signIn" } }));

  handle("knock", v.tuple([v.string()]), ([server]) => library.api(server)?.knock());

  const uploads = new Map<string, AbortController>();
  handle("upload", v.tuple([v.string(), v.string(), Path, v.record(v.string(), v.string()), v.pipe(v.string(), v.nonEmpty()), v.pipe(v.string(), v.regex(/^[\w.-]+$/))]), async ([server, id, path, fields, file, name], page): Promise<Answer> => {
    const api = library.api(server), stop = new AbortController();
    if (!api) return { ok: false, refusal: { kind: "signIn" } };
    uploads.set(id, stop);
    try {
      return await told(async () => api.send(path, await uploadOf(file, name, fields, share => page.isDestroyed() || page.send("uploadProgress", id, share), stop.signal)));
    } finally {
      uploads.delete(id);
    }
  });
  ipcMain.on("stopUpload", (event, id) => isOurs(event.sender, event.senderFrame) && uploads.get(id)?.abort());

  const consoles = new Map<string, Console>(), own = (page: WebContents, id: string) => `${page.id} ${id}`;
  handle("openConsole", v.tuple([v.string(), v.string(), Target]), async ([server, id, target], page) => {
    if (!library.api(server)) return { ok: false, refusal: { kind: "signIn" } };
    const answer = await told(() => openConsole(library.root(server), target));
    if (!answer.ok) return answer;
    // The window may be gone by then.
    if (page.isDestroyed()) return answer.data.close();
    const close = () => answer.data.close();
    consoles.set(own(page, id), answer.data);
    page.once("destroyed", close);
    // Once the page knows that it is open.
    setImmediate(() => answer.data.listen(bytes => page.isDestroyed() || page.send("console", id, bytes), refusal => {
      consoles.delete(own(page, id));
      if (page.isDestroyed()) return;
      page.off("destroyed", close);
      page.send("consoleEnd", id, refusal);
    }));
    return { ok: true, password: answer.data.password };
  });
  const listen = <Shape extends v.GenericSchema<unknown, unknown>>(name: string, shape: Shape, answer: (console: Console, args: v.InferOutput<Shape>) => void) =>
    ipcMain.on(name, (event, id, ...args) => {
      const console = isOurs(event.sender, event.senderFrame) && typeof id === "string" ? consoles.get(own(event.sender, id)) : undefined;
      if (console) answer(console, v.parse(shape, args));
    });
  listen("consoleSend", v.tuple([v.instance(Uint8Array)]), (console, [bytes]) => console.send(bytes));
  listen("consoleResize", v.tuple([v.number(), v.number()]), (console, [columns, rows]) => console.resize(columns, rows));
  listen("consoleRead", v.tuple([v.number()]), (console, [size]) => console.acknowledge(size));
  listen("consoleClose", v.tuple([]), console => console.close());

  handle("showConsoleWindow", v.tuple([Place]), ([place]) => windows.show(place));
  handle("closeConsoleWindow", v.tuple([Place]), ([place]) => windows.close(other => samePlace(place, other)));
  handle("consoleWindows", v.tuple([]), (): Place[] => windows.open);
}
