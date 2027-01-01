import type { Carried, Method, Parameters } from "../../bridge.ts";
import { Line, type Load, Refused } from "./line.ts";

/** What opens a server, in the headers of a request. */
export type Credential = Record<string, string>;

export const byToken = (id: string, secret: string): Credential => ({ Authorization: `PVEAPIToken=${id}=${secret}` });
export const bySession = (ticket: string, csrf: string): Credential => ({ Cookie: `PVEAuthCookie=${encodeURIComponent(ticket)}`, CSRFPreventionToken: csrf });

/** Calls one server as one account. */
export class Api {
  readonly #line: Line;
  readonly #credential: Credential;

  constructor(line: Line, credential: Credential = {}) {
    this.#line = line;
    this.#credential = credential;
  }

  /** The same line, as somebody else. */
  as(credential: Credential): Api {
    return new Api(this.#line, credential);
  }

  /** What Proxmox put under `data`. Throws `Refused`. */
  async call(method: Method, path: string[], parameters?: Carried): Promise<unknown> {
    return (await this.ask(method, path, parameters)).data;
  }

  /** With what it put beside. */
  async ask(method: Method, path: string[], parameters: Carried = {}): Promise<Opened> {
    const form = new URLSearchParams(Object.entries(parameters).flatMap(([name, value]) => [value].flat().map(one => [name, one]))).toString(), hasBody = method === "POST" || method === "PUT";
    const { status, body } = await this.#line.exchange({
      method,
      // With `json`, version 8 leaves its messages in the HTTP reason phrase.
      path: `/api2/extjs${path.map(part => `/${encodeURIComponent(part)}`).join("")}${!hasBody && form ? `?${form}` : ""}`,
      headers: this.#credential,
      ...(hasBody ? { body: form } : {}),
    });
    return open(status, body);
  }

  async send(path: string[], load: Load): Promise<unknown> {
    const { status, body } = await this.#line.exchange({ method: "POST", path: `/api2/extjs${path.map(part => `/${encodeURIComponent(part)}`).join("")}`, headers: this.#credential, load });
    return open(status, body).data;
  }

  /** A conversation that stays open. */
  converse(path: string[], parameters: Parameters): ReturnType<Line["converse"]> {
    return this.#line.converse(`/api2/json${path.map(part => `/${encodeURIComponent(part)}`).join("")}?${new URLSearchParams(parameters).toString()}`, this.#credential);
  }

  knock = (): ReturnType<Line["knock"]> => this.#line.knock();

  close(): void {
    this.#line.close();
  }
}

type Opened = { data: unknown; beside: Record<string, unknown> };

/** `{"success":1,"data":…}`, or `{"success":0,"status":500,"message":…}`: HTTP says 200 in both cases. */
export function open(status: number, body: string): Opened {
  const envelope = parse(body);
  // What a program of the server prints, passed on as it comes: a journal. It says what it found, and not that all went well.
  if (status === 200 && envelope && "data" in envelope && !("success" in envelope)) return { data: envelope.data, beside: {} };
  if (!envelope || !("success" in envelope)) throw new Refused(unwrapped(status));
  if (Number(envelope.success)) {
    const { success: _, data, ...beside } = envelope;
    return { data, beside };
  }

  const details = Object.entries((envelope.errors as Record<string, unknown> | null) ?? {}).map(([name, reason]) => `${name}: ${String(reason)}`);
  const message = [String(envelope.message ?? ""), ...details].map(line => line.trim()).filter(Boolean).join("\n") || "Proxmox n’a pas dit pourquoi.";
  // Said with one status or another, and only by its words.
  if (/only root(@pam)? (can|may)|only allowed for root@pam|user != root@pam/i.test(message)) throw new Refused({ kind: "rootOnly", message });
  if (Number(envelope.status) === 401) throw new Refused({ kind: "signIn" });
  throw new Refused({ kind: Number(envelope.status) === 403 ? "forbidden" : "rejected", message });
}

function parse(body: string): Record<string, unknown> | undefined {
  try {
    const value: unknown = JSON.parse(body);
    return typeof value === "object" && value !== null ? (value as Record<string, unknown>) : undefined;
  } catch {
    return undefined;
  }
}

/** An answer that never went through Proxmox's own wrapping. */
function unwrapped(status: number): Refused["refusal"] {
  // A bad token or ticket is refused before it.
  if (status === 401) return { kind: "signIn" };
  // Something stands in front, and Proxmox does not answer it.
  if (status >= 502 && status <= 504) return { kind: "unreachable", message: `HTTP ${status}` };
  if (status >= 595 && status <= 599) return { kind: "rejected", message: `Ce serveur du cluster ne répond pas (HTTP ${status}).` };
  if (status >= 500) return { kind: "rejected", message: `HTTP ${status}` };
  return { kind: "stranger" };
}
