import * as v from "valibot";
import type WebSocket from "ws";
import type { ConsoleTarget, Parameters, Refusal } from "../../bridge.ts";
import type { Api } from "./api.ts";
import { Refused } from "./line.ts";
import type { Root } from "./root.ts";

/** What Proxmox hands out for one console: a port of the host that waits 10 seconds for somebody, and the ticket that opens it, good for 40. @property user whom the ticket was made for, `root@pam!trame`: it opens nothing to anybody else */
const Pass = v.object({ user: v.string(), ticket: v.string(), port: v.pipe(v.union([v.string(), v.number()]), v.transform(String)), password: v.nullish(v.string()) });
type Pass = v.InferOutput<typeof Pass>;
const Status = v.object({ status: v.string(), serial: v.nullish(v.union([v.boolean(), v.number(), v.string()])) });

const refused = (message: string) => new Refused({ kind: "rejected", message });

/** What the terminal of Proxmox takes: its orders are text, and say how long they are. What it gives back is the machine's own, with nothing around it. */
const orders = {
  typed: (bytes: Uint8Array) => Buffer.concat([Buffer.from(`0:${bytes.length}:`), bytes]),
  size: (columns: number, rows: number) => `1:${columns}:${rows}:`,
  stillHere: "2",
};

/** How much may wait to be read before nothing more is taken from the machine. */
const room = 1 << 20;

/** One side of a conversation: keeps what the other says until somebody takes it. */
class Ear {
  readonly socket: WebSocket;
  readonly #heard: Buffer[] = [];
  #fault: Refusal | undefined;
  #isOver = false;
  #tell: () => void = () => {};

  constructor(socket: WebSocket) {
    this.socket = socket;
    socket.on("message", data => (this.#heard.push(data as Buffer), this.#tell()));
    socket.on("error", () => (this.#fault = { kind: "unreachable", message: "La connexion a été coupée." }));
    socket.on("close", code => {
      // 1006: the line broke before anybody said goodbye.
      if (code === 1006) this.#fault ??= { kind: "unreachable", message: "Le serveur a raccroché." };
      this.#isOver = true;
      this.#tell();
    });
    socket.resume();
  }

  /** The next thing that is said, nothing when the other side hangs up. */
  async next(): Promise<Buffer | undefined> {
    if (!this.#heard.length && !this.#isOver) await new Promise<void>((resolve, reject) => {
      // When nobody is behind the port any more, Proxmox never answers.
      const deadline = setTimeout(() => (this.socket.terminate(), reject(new Refused({ kind: "unreachable", message: "Le serveur ne répond pas." }))), 15_000);
      this.#tell = () => (clearTimeout(deadline), resolve());
    });
    return this.#heard.shift();
  }

  putBack(bytes: Buffer): void {
    if (bytes.length) this.#heard.unshift(bytes);
  }

  /** All of it, from here on. */
  follow(hear: (bytes: Buffer) => void, end: (fault: Refusal | undefined) => void): void {
    this.#tell = () => {
      for (const bytes of this.#heard.splice(0)) hear(bytes);
      if (this.#isOver) end(this.#fault);
    };
    this.#tell();
  }
}

/** A console that is open. */
export class Console {
  readonly password: string;
  readonly #ear: Ear;
  readonly #isTerminal: boolean;
  #unread = 0;

  constructor(ear: Ear, isTerminal: boolean, password = "") {
    [this.#ear, this.#isTerminal, this.password] = [ear, isTerminal, password];
  }

  /** From here on. @param end with nothing when the machine has hung up by itself */
  listen(hear: (bytes: Buffer) => void, end: (refusal: Refusal | undefined) => void): void {
    // The host hangs up on a conversation where nobody has said anything for a quarter of an hour.
    const reminder = setInterval(() => (this.#isTerminal ? this.#say(orders.stillHere) : this.#ear.socket.ping()), 30_000);
    this.#ear.follow(bytes => {
      this.#unread += bytes.length;
      if (this.#unread > room) this.#ear.socket.pause();
      hear(bytes);
    }, fault => {
      clearInterval(reminder);
      end(fault);
    });
  }

  /** So much has been read. */
  acknowledge(size: number): void {
    this.#unread -= size;
    if (this.#ear.socket.isPaused && this.#unread < room / 2) this.#ear.socket.resume();
  }

  send(bytes: Uint8Array): void {
    if (bytes.length) this.#say(this.#isTerminal ? orders.typed(bytes) : bytes);
  }

  resize(columns: number, rows: number): void {
    // A window has no room for a moment while it takes shape. Proxmox counts up to 65535, then starts again from 0.
    if (this.#isTerminal && columns > 0 && rows > 0) this.#say(orders.size(Math.min(columns, 65_535), Math.min(rows, 65_535)));
  }

  close(): void {
    this.#ear.socket.close();
    // A server that is gone never says goodbye, and a paused line does not hear it.
    setTimeout(() => this.#ear.socket.terminate(), 1_000).unref();
  }

  #say(words: Uint8Array | string): void {
    const { socket } = this.#ear;
    if (socket.readyState === socket.OPEN) socket.send(words, { binary: true });
  }
}

export function openConsole(root: Root, target: ConsoleTarget): Promise<Console> {
  switch (target.is) {
    case "terminal": return root.letIn(async api => {
      const status = await running(api, target.path);
      if (target.path[2] === "qemu" && !Number(status.serial ?? 0)) throw refused("Elle n’a pas de port série.");
      return terminal(api, target.path);
    });
    case "screen": return root.letIn(async api => {
      await running(api, target.path);
      // Without `websocket`, that port of the host expects TLS.
      const { ear, pass } = await connect(api, target.path, "vncproxy", { websocket: "1" });
      // A VNC server speaks first. When there is none, the host hangs up instead.
      const first = await ear.next();
      if (!first) throw refused("Elle n’a pas d’écran à montrer.");
      // VNC compares eight characters. Before 8.4.19 and 9.1.9 Proxmox made none for it, and they were the first of the ticket.
      ear.putBack(first);
      return new Console(ear, false, (pass.password ?? pass.ticket).slice(0, 8));
    });
    // As root, who does not have to log in: a token would.
    case "shell": return root.only("La console du serveur n’est ouverte qu’à root.", api => terminal(api, ["nodes", target.node], { cmd: target.program }));
  }
}

/** Proxmox also gives a console to a machine that is off: it hangs up a second later without a word, and leaves a failed task in the log. */
async function running(api: Api, path: string[]): Promise<v.InferOutput<typeof Status>> {
  const status = v.safeParse(Status, await api.call("GET", [...path, "status", "current"]));
  if (!status.success) throw refused("Réponse inattendue de Proxmox.");
  if (status.output.status !== "running") throw refused("La machine est éteinte.");
  return status.output;
}

async function terminal(api: Api, path: string[], parameters: Parameters = {}): Promise<Console> {
  const { ear, pass } = await connect(api, path, "termproxy", parameters);
  ear.socket.send(`${pass.user}:${pass.ticket}\n`);
  let answer = Buffer.alloc(0);
  while (answer.length < 2) {
    const more = await ear.next();
    // It hangs up without a word on whoever it does not accept.
    if (!more) throw refused("Avant les versions 8.4.19 et 9.1.9, Proxmox n’ouvre pas de terminal à un jeton d’API. Une mise à jour suffit.");
    answer = Buffer.concat([answer, more]);
  }
  if (answer.subarray(0, 2).toString() !== "OK") {
    ear.socket.terminate();
    throw refused("Réponse inattendue de Proxmox.");
  }
  ear.putBack(answer.subarray(2));
  return new Console(ear, true);
}

async function connect(api: Api, path: string[], command: string, parameters: Parameters): Promise<{ ear: Ear; pass: Pass }> {
  const pass = v.safeParse(Pass, await api.call("POST", [...path, command], parameters));
  if (!pass.success) throw refused("Réponse inattendue de Proxmox.");
  return { pass: pass.output, ear: new Ear(await api.converse([...path, "vncwebsocket"], { port: pass.output.port, vncticket: pass.output.ticket })) };
}
