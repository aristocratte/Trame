import { randomBytes } from "node:crypto";
import type { IncomingMessage } from "node:http";
import type { Duplex } from "node:stream";
import { WebSocket, WebSocketServer } from "ws";

/** The consoles of a small server: a shell that knows three words, and a screen with a picture on it. */
export class Consoles {
  readonly #sockets = new WebSocketServer({ noServer: true });
  readonly #passes = new Map<string, { kind: "terminal" | "screen"; name: string; password: string }>();
  /** What has been said to them, in order. */
  readonly heard: string[] = [];

  /** @param name whose console it is */
  pass(kind: "terminal" | "screen", name: string): object {
    const ticket = `PVEVNC:${randomBytes(6).toString("base64")}::`, password = randomBytes(4).toString("hex");
    this.#passes.set(ticket, { kind, name, password });
    return { user: "root@pam!trame", ticket, port: "5900", upid: "UPID:aris:", ...(kind === "screen" ? { password } : {}) };
  }

  welcome(request: IncomingMessage, line: Duplex, head: Buffer): void {
    const ticket = new URL(request.url ?? "/", "https://replay").searchParams.get("vncticket") ?? "", pass = this.#passes.get(ticket);
    if (!pass) return void line.end("HTTP/1.1 401 No ticket\r\nContent-Length: 0\r\n\r\n");
    this.#passes.delete(ticket);
    this.#sockets.handleUpgrade(request, line, head, socket => (pass.kind === "terminal" ? this.#shell(socket, ticket, pass.name) : this.#screen(socket)));
  }

  close(): void {
    for (const socket of this.#sockets.clients) socket.terminate();
  }

  #shell(socket: WebSocket, ticket: string, name: string): void {
    let isIn = false, typed = "", heard = Buffer.alloc(0);
    const say = (text: string) => socket.send(Buffer.from(text)), prompt = () => say(`\x1b]0;root@${name}: ~\x07\x1b[1;32mroot@${name}\x1b[0m:\x1b[1;34m~\x1b[0m# `);
    const run = (line: string) => {
      if (line === "exit") return socket.close(1000);
      if (line === "flot") for (let index = 0; index < 400; index += 1) socket.send(Buffer.alloc(16_384, `${index} `));
      else if (line === "ls") say("\x1b[1;34mbin\x1b[0m   \x1b[1;34metc\x1b[0m   \x1b[1;34mhome\x1b[0m  \x1b[1;32minstall.sh\x1b[0m  notes.txt\r\n");
      else if (line) say(`bash: ${line}: command not found\r\n`);
      prompt();
    };
    socket.on("message", data => {
      if (!isIn) {
        isIn = data.toString() === `root@pam!trame:${ticket}\n`;
        if (!isIn) return socket.close();
        say("OK");
        say(`Linux ${name} 6.12.48-amd64 #1 SMP Debian 6.12.48-1 x86_64\r\n\r\nLast login: Fri Jan  1 09:12:44 CET 2027 on tty1\r\n`);
        return prompt();
      }
      heard = Buffer.concat([heard, data as Buffer]);
      while (heard.length) {
        const order = heard.toString("latin1").match(/^(?:2|1:(\d+):(\d+):|0:(\d+):)/);
        if (!order) return;
        const size = Number(order[3] ?? 0);
        if (heard.length < order[0].length + size) return;
        const text = heard.subarray(order[0].length, order[0].length + size).toString();
        heard = heard.subarray(order[0].length + size);
        this.heard.push(order[3] ? text : order[0]);
        for (const letter of text) {
          if (letter === "\r") {
            say("\r\n");
            run(typed.trim());
            typed = "";
          } else if (letter === "\x7f") typed && (typed = typed.slice(0, -1), say("\b \b"));
          else (typed += letter), say(letter);
        }
      }
    });
  }

  /** RFB 3.8, as QEMU speaks it: eight characters to get in, then a picture. */
  #screen(socket: WebSocket): void {
    const width = 1024, height = 640;
    let step: "version" | "security" | "answer" | "start" | "live" = "version", heard = Buffer.alloc(0), isDrawn = false;
    const say = (...numbers: number[]) => socket.send(Buffer.from(numbers)), two = (number: number) => [number >> 8, number & 255];
    const sizes: Record<number, (message: Buffer) => number> = { 0: () => 20, 2: message => 4 + 4 * message.readUInt16BE(2), 3: () => 10, 4: () => 8, 5: () => 6, 6: message => 8 + Math.abs(message.readInt32BE(4)), 150: () => 10, 248: () => 9 + 0, 255: () => 12 };
    socket.send(Buffer.from("RFB 003.008\n"));
    socket.on("message", data => {
      heard = Buffer.concat([heard, data as Buffer]);
      const take = (size: number) => (heard.length < size ? undefined : ([heard.subarray(0, size), (heard = heard.subarray(size))][0] as Buffer));
      for (;;) {
        if (step === "version") { if (!take(12)) return; say(1, 2); step = "security"; }
        else if (step === "security") { if (!take(1)) return; socket.send(randomBytes(16)); step = "answer"; }
        else if (step === "answer") { if (!take(16)) return; say(0, 0, 0, 0); step = "start"; }
        else if (step === "start") {
          if (!take(1)) return;
          const name = Buffer.from("QEMU (home-lab)");
          socket.send(Buffer.concat([Buffer.from([...two(width), ...two(height), 32, 24, 0, 1, 0, 255, 0, 255, 0, 255, 16, 8, 0, 0, 0, 0, 0, 0, 0, name.length]), name]));
          step = "live";
        } else {
          const kind = heard[0];
          if (kind === undefined || (kind === 2 && heard.length < 4) || (kind === 6 && heard.length < 8)) return;
          const message = take(sizes[kind]?.(heard) ?? heard.length);
          if (!message) return;
          if (kind === 4) this.heard.push(`key ${message.readUInt32BE(4).toString(16)} ${message[1]}`);
          if (kind === 255) this.heard.push(`code ${message.readUInt32BE(8).toString(16)} ${message[3]}`);
          // The whole picture once, with the news that keys can be told by their place. QEMU then waits for something to change.
          if (kind === 3 && !isDrawn) {
            isDrawn = true;
            socket.send(Buffer.concat([Buffer.from([0, 0, ...two(2), 0, 0, 0, 0, ...two(width), ...two(height), 0, 0, 0, 0]), picture(width, height), Buffer.from([0, 0, 0, 0, 0, 0, 0, 0, 255, 255, 254, 254])]));
          }
        }
      }
    });
  }
}

/** A quiet desktop: a ground, a bar and two windows. */
function picture(width: number, height: number): Buffer {
  const pixels = Buffer.alloc(width * height * 4), fill = (x: number, y: number, w: number, h: number, [red, green, blue]: [number, number, number]) => {
    for (let row = y; row < y + h; row += 1) for (let column = x; column < x + w; column += 1) pixels.set([red, green, blue, 255], (row * width + column) * 4);
  };
  for (let row = 0; row < height; row += 1) fill(0, row, width, 1, [28 + row / 20, 46 + row / 14, 74 + row / 8]);
  fill(0, 0, width, 28, [20, 22, 28]);
  fill(120, 90, 480, 320, [238, 238, 240]);
  fill(120, 90, 480, 30, [52, 56, 66]);
  fill(520, 250, 380, 280, [24, 26, 32]);
  fill(520, 250, 380, 28, [70, 74, 86]);
  for (let line = 0; line < 9; line += 1) fill(144, 146 + line * 26, 180 + ((line * 67) % 240), 9, [176, 180, 190]);
  for (let line = 0; line < 8; line += 1) fill(540, 298 + line * 24, 90 + ((line * 83) % 220), 8, line % 3 ? [150, 156, 170] : [90, 190, 130]);
  return pixels;
}
