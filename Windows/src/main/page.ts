import { ipcMain, shell, type WebContents } from "electron";
import * as v from "valibot";
import type { Answer } from "../bridge.ts";
import type { Door } from "./servers/door.ts";
import type { Library } from "./servers/library.ts";
import { Refused } from "./servers/line.ts";

const Form = v.object({ address: v.string(), user: v.string(), realm: v.string(), password: v.string(), accepted: v.optional(v.string()) });
/** A name in the address of a request: never a way up. */
const Segment = v.pipe(v.string(), v.nonEmpty(), v.check(part => part !== "." && part !== ".."));
const Call = v.tuple([v.string(), v.picklist(["GET", "POST", "PUT", "DELETE"]), v.pipe(v.array(Segment), v.nonEmpty()), v.optional(v.record(v.string(), v.string()))]);

/** Answers what the page asks for: see `Bridge`. Whatever it sends is checked here. */
export function answerPage(page: WebContents, library: Library, door: Door): void {
  const handle = <Shape extends v.GenericSchema<unknown, unknown>>(name: string, shape: Shape, answer: (args: v.InferOutput<Shape>) => unknown) => {
    ipcMain.removeHandler(name);
    ipcMain.handle(name, (event, ...args) => {
      // Only the window itself, and nothing it might have been led to.
      if (event.sender !== page || event.senderFrame !== page.mainFrame) throw new Error("unknown page");
      return answer(v.parse(shape, args));
    });
  };
  handle("servers", v.tuple([]), () => library.list());
  handle("signIn", v.tuple([Form]), ([form]) => door.signIn({ ...form, accepted: form.accepted } as Parameters<Door["signIn"]>[0]));
  handle("confirm", v.tuple([v.string(), v.string()]), ([attempt, code]) => door.confirm(attempt, code));
  handle("forget", v.tuple([v.string()]), ([server]) => library.forget(server));
  handle("rename", v.tuple([v.string(), v.pipe(v.string(), v.trim(), v.nonEmpty())]), ([server, name]) => library.rename(server, name));
  handle("enterAsRoot", v.tuple([v.string(), v.string()]), ([server, password]) => library.root(server).enter(password));
  handle("confirmRoot", v.tuple([v.string(), v.string()]), ([server, code]) => library.root(server).confirm(code));
  handle("leaveRoot", v.tuple([v.string()]), ([server]) => library.root(server).leave());
  // A note comes from the server: it may lead to a page, not start something on this computer.
  handle("openLink", v.tuple([v.pipe(v.string(), v.url(), v.regex(/^(https?|mailto):/i))]), ([address]) => shell.openExternal(address));
  handle("call", Call, async ([server, method, path, parameters]): Promise<Answer> => {
    const api = library.api(server);
    if (!api) return { ok: false, refusal: { kind: "signIn" } };
    try {
      return { ok: true, data: await library.root(server).letIn(as => as.call(method, path, parameters)) };
    } catch (error) {
      if (error instanceof Refused) return { ok: false, refusal: error.refusal };
      throw error;
    }
  });
}
