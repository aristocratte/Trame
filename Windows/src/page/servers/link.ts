import type { Answer, Carried, ConsoleAnswer, ConsoleEars, ConsoleTarget, Ends, Method, Parameters, Refusal } from "../../bridge.ts";
import { Store } from "../store.ts";

/** Why something could not be read, or done. */
export class Unread extends Error {
  readonly refusal: Refusal;

  constructor(refusal: Refusal) {
    super("message" in refusal ? refusal.message : refusal.kind);
    this.refusal = refusal;
  }
}

/** Somebody has to type the password of root before Proxmox is asked again. */
export type RootQuestion = { refusal: string; answer: (isIn: boolean) => void };

/** One server, asked and told. What can be asked is written with what it is about: `proxmox/…`. */
export class Link {
  readonly server: string;
  readonly rootQuestion = new Store<RootQuestion | undefined>(undefined);
  /** He is in, and can be shown out. */
  readonly isRootIn = new Store(false);
  #asked: Promise<boolean> | undefined;

  constructor(server: string) {
    this.server = server;
  }

  /** @param understand is also given what Proxmox puts beside the data */
  async get<Value>(path: string[], understand: (data: unknown, beside: Record<string, unknown>) => Value, parameters?: Parameters): Promise<Value> {
    const { data, beside = {} } = await this.#call("GET", path, parameters);
    try {
      return understand(data, beside);
    } catch {
      throw new Unread({ kind: "rejected", message: `Réponse inattendue de Proxmox\u00A0: /${path.join("/")}` });
    }
  }

  /** See `Bridge.knock`. */
  knock = (): Promise<Ends | undefined> => window.trame.knock(this.server);

  async send(method: Method, path: string[], parameters?: Carried): Promise<unknown> {
    return (await this.#call(method, path, parameters)).data;
  }

  /** For what Proxmox never takes from a token. */
  async sendAsRoot(method: Method, path: string[], parameters?: Carried): Promise<unknown> {
    return (await this.#call(method, path, parameters, "callAsRoot")).data;
  }

  async #call(method: Method, path: string[], parameters?: Carried, way: "call" | "callAsRoot" = "call"): Promise<Extract<Answer, { ok: true }>> {
    const answer = await window.trame[way](this.server, method, path, parameters);
    if (answer.ok) return answer;
    if (answer.refusal.kind === "rootOnly" && (await this.#askForRoot(answer.refusal.message))) return this.#call(method, path, parameters, way);
    throw new Unread(answer.refusal);
  }

  async upload(path: string[], fields: Parameters, file: File, name: string, tell: (share: number) => void, stop: AbortSignal): Promise<unknown> {
    const id = crypto.randomUUID(), halt = () => window.trame.stopUpload(id);
    stop.addEventListener("abort", halt, { once: true });
    const answer = await window.trame.upload(this.server, id, path, fields, file, name, tell);
    stop.removeEventListener("abort", halt);
    if (answer.ok) return answer.data;
    throw new Unread(answer.refusal);
  }

  async openConsole(target: ConsoleTarget, ears: ConsoleEars): Promise<ConsoleAnswer> {
    const answer = await window.trame.openConsole(this.server, target, ears);
    return !answer.ok && answer.refusal.kind === "rootOnly" && (await this.#askForRoot(answer.refusal.message)) ? this.openConsole(target, ears) : answer;
  }

  async leaveRoot(): Promise<void> {
    await window.trame.leaveRoot(this.server);
    this.isRootIn.set(false);
  }

  /** Several calls refused together ask once. */
  #askForRoot(refusal: string): Promise<boolean> {
    this.#asked ??= new Promise<boolean>(resolve => {
      this.rootQuestion.set({
        refusal,
        answer: isIn => {
          this.#asked = undefined;
          this.rootQuestion.set(undefined);
          this.isRootIn.set(isIn);
          resolve(isIn);
        },
      });
    });
    return this.#asked;
  }
}

/** Runs a question whose answer may not come, and says why it has not. */
export async function attempt<Value>(ask: () => Promise<Value>): Promise<{ value: Value } | { refusal: Refusal }> {
  try {
    return { value: await ask() };
  } catch (error) {
    if (error instanceof Unread) return { refusal: error.refusal };
    throw error;
  }
}
