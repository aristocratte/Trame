import https from "node:https";
import { isIP } from "node:net";
import { type Duplex, Readable } from "node:stream";
import tls from "node:tls";
import WebSocket from "ws";
import type { Certificate, Ends, Method, Refusal } from "../../bridge.ts";
import type { Address } from "./address.ts";

/** How we decide that the right machine answers. */
export type Trust =
  | { kind: "system" }
  /** Somebody accepted this very certificate. Any other is refused. */
  | { kind: "pinned"; fingerprint: string };

export const trustIn = (certificate: Certificate): Trust => (certificate.isVouchedFor ? { kind: "system" } : { kind: "pinned", fingerprint: certificate.fingerprint });

/** Carries a `Refusal` to whoever has asked. */
export class Refused extends Error {
  readonly refusal: Refusal;

  constructor(refusal: Refusal) {
    super("message" in refusal ? refusal.message : refusal.kind);
    this.refusal = refusal;
  }
}

class Dropped extends Refused {}

/** Something too large to be held: it is read as it is sent. @property tell how many bytes have gone */
export type Load = { type: string; size: number; open: () => Readable; tell: (sent: number) => void; stop: AbortSignal };
export type Request = { method: Method; path: string; headers?: Record<string, string>; body?: string; load?: Load };

/** A way to one server. Its certificate is judged before any byte of a request leaves. */
export class Line {
  /** The last certificate the server showed, accepted or not. */
  presented: Certificate | undefined;
  readonly #address: Address;
  readonly #gate: () => Gate;
  readonly #agent: Gate;

  /** @param trust `"look"` takes any certificate, to see which one is there: nothing secret may follow. */
  constructor(address: Address, trust: Trust | "look") {
    this.#address = address;
    this.#gate = () => new Gate(certificate => {
      this.presented = certificate;
      return trust === "look" || (trust.kind === "system" ? certificate.isVouchedFor : certificate.fingerprint === trust.fingerprint);
    });
    this.#agent = this.#gate();
  }

  async exchange(asked: Request): Promise<{ status: number; body: string }> {
    try {
      return await this.#attempt(asked);
    } catch (error) {
      // The server had just let go of a connection we kept: to read again does no harm.
      if (asked.method === "GET" && error instanceof Dropped) return this.#attempt(asked);
      throw error;
    }
  }

  /** Comes in by a new connection, as those we keep go on behind a firewall that has just shut. @returns its two ends, nothing when nobody answers */
  async knock(): Promise<Ends | undefined> {
    const gate = this.#gate(), { host, port } = this.#address, plain = (address = "") => address.split("%")[0]!;
    try {
      return await new Promise<Ends>((resolve, reject) => {
        const request = https.request({ agent: gate, host, port, path: "/api2/json/access/domains", timeout: 8_000 }, answer => {
          const { localAddress, remoteAddress } = answer.socket;
          answer.resume();
          answer.on("end", () => resolve({ source: plain(localAddress), destination: plain(remoteAddress) }));
          answer.on("error", reject);
        });
        request.on("timeout", () => request.destroy(new Error("nobody answers")));
        request.on("error", reject);
        request.end();
      });
    } catch {
      return undefined;
    } finally {
      gate.destroy();
    }
  }

  #attempt({ method, path, headers = {}, body, load }: Request): Promise<{ status: number; body: string }> {
    return new Promise((resolve, reject) => {
      const { host, port } = this.#address;
      // Proxmox takes no file whose length it does not know. Once it has everything, it still has to put it down.
      const length = load ? { "Content-Type": load.type, "Content-Length": String(load.size) } : body === undefined ? {} : { "Content-Type": "application/x-www-form-urlencoded", "Content-Length": String(Buffer.byteLength(body)) };
      const request = https.request({ agent: this.#agent, host, port, method, path, headers: { ...headers, ...length }, timeout: load ? 10 * patience : patience, ...(load ? { signal: load.stop } : {}) }, answer => {
        const pieces: Buffer[] = [];
        answer.on("data", (piece: Buffer) => pieces.push(piece));
        answer.on("end", () => resolve({ status: answer.statusCode ?? 0, body: Buffer.concat(pieces).toString("utf8") }));
        answer.on("error", error => reject(asRefusal(error)));
      });
      request.on("timeout", () => request.destroy(new Refused({ kind: "unreachable", message: words.ETIMEDOUT })));
      request.on("error", error => reject(request.reusedSocket && (error as NodeJS.ErrnoException).code === "ECONNRESET" ? new Dropped({ kind: "unreachable", message: words.ECONNRESET }) : asRefusal(error)));
      if (!load) return void request.end(body);
      let sent = 0;
      const source = load.open();
      source.on("data", (piece: Buffer) => load.tell((sent += piece.length)));
      source.on("error", error => request.destroy(new Refused({ kind: "rejected", message: `Le fichier ne se lit plus\u00A0: ${error.message}` })));
      request.on("close", () => source.destroy());
      source.pipe(request);
    });
  }

  /** The same way in, for a conversation that stays open. Open once it is given back. */
  converse(path: string, headers: Record<string, string>): Promise<WebSocket> {
    return new Promise((resolve, reject) => {
      const { host, port } = this.#address, socket = new WebSocket(`wss://${host.includes(":") ? `[${host}]` : host}:${port}${path}`, { agent: this.#agent, headers, perMessageDeflate: false, handshakeTimeout: 15_000 });
      // What the machine says first comes with the answer: it waits for somebody to hear it.
      socket.once("open", () => (socket.pause(), resolve(socket)));
      socket.once("unexpected-response", (_, { statusCode = 0 }) => {
        socket.terminate();
        // The account was good enough for the ticket a moment ago.
        reject(new Refused({ kind: "rejected", message: statusCode === 401 ? "La console a mis trop de temps à s’ouvrir." : "Ce qui se trouve devant Proxmox, un proxy sans doute, ne laisse pas passer les WebSockets." }));
      });
      socket.on("error", error => reject(asRefusal(error)));
    });
  }

  close(): void {
    this.#agent.destroy();
  }
}

const patience = 20_000;

class Gate extends https.Agent {
  readonly #accepts: (certificate: Certificate) => boolean;

  constructor(accepts: (certificate: Certificate) => boolean) {
    super({ keepAlive: true, maxSockets: 6 });
    this.#accepts = accepts;
  }

  override createConnection(options: https.RequestOptions, done?: (error: Error | null, stream: Duplex) => void): undefined {
    const host = String(options.host);
    // Judged below, once it has been read: a certificate that Proxmox has signed itself is never valid for anybody else.
    const socket = tls.connect({ host, port: Number(options.port), rejectUnauthorized: false, ...(isIP(host) ? {} : { servername: host }) });
    const deadline = setTimeout(() => socket.destroy(new Refused({ kind: "unreachable", message: words.ETIMEDOUT })), 10_000);
    const fail = (error: Error) => {
      clearTimeout(deadline);
      done?.(error, socket);
    };
    socket.once("error", fail);
    socket.once("secureConnect", () => {
      clearTimeout(deadline);
      socket.off("error", fail);
      const certificate = read(socket);
      if (this.#accepts(certificate)) return done?.(null, socket);
      socket.destroy();
      done?.(new Refused({ kind: "certificate", certificate }), socket);
    });
  }
}

function read(socket: tls.TLSSocket): Certificate {
  const { fingerprint256, subject } = socket.getPeerCertificate();
  const name = subject?.CN as string | string[] | undefined;
  const commonName = Array.isArray(name) ? name[0] : name;
  return { fingerprint: fingerprint256, isVouchedFor: socket.authorized, ...(commonName ? { commonName } : {}) };
}

const words = {
  ENOTFOUND: "Ce nom ne mène à aucun serveur.",
  EAI_AGAIN: "Ce nom ne mène à aucun serveur.",
  ECONNREFUSED: "Rien n’écoute à ce port.",
  EHOSTUNREACH: "Aucun chemin n’y mène.",
  ENETUNREACH: "Aucun chemin n’y mène.",
  ETIMEDOUT: "Personne ne répond à cette adresse.",
  ECONNRESET: "La connexion a été coupée.",
} as const;

function asRefusal(error: Error): Error {
  if (error instanceof Refused) return error;
  const code = (error as NodeJS.ErrnoException).code ?? "";
  // Something speaks there, and not TLS.
  if (code.startsWith("ERR_SSL") || code === "EPROTO" || code.startsWith("HPE_")) return new Refused({ kind: "stranger" });
  return new Refused({ kind: "unreachable", message: code in words ? words[code as keyof typeof words] : error.message });
}
