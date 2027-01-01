import { mkdir, readFile, rename, writeFile } from "node:fs/promises";
import { dirname } from "node:path";
import * as v from "valibot";
import type { Server } from "../../bridge.ts";
import { type Address, displayName } from "./address.ts";
import { Api, byToken } from "./api.ts";
import { Line, type Trust } from "./line.ts";
import { Root } from "./root.ts";

/** Hides what goes to the disk, so that only this account of this computer reads it again. */
export interface Vault {
  readonly isReady: boolean;
  hide(text: string): string;
  reveal(hidden: string): string;
}

const Saved = v.object({
  id: v.string(),
  name: v.string(),
  address: v.object({ host: v.string(), port: v.number() }),
  trust: v.variant("kind", [v.object({ kind: v.literal("system") }), v.object({ kind: v.literal("pinned"), fingerprint: v.string() })]),
  /** `root@pam!trame-pc-de-aris-7c1e`, and its secret as the vault has hidden it. */
  token: v.object({ id: v.string(), hidden: v.string() }),
});
type Saved = v.InferOutput<typeof Saved>;

/** The servers this computer knows, and the way into each. */
export class Library {
  #servers: Saved[] = [];
  readonly #open = new Map<string, Api>();
  readonly #roots = new Map<string, Root>();
  readonly #file: string;
  readonly #vault: Vault;

  private constructor(file: string, vault: Vault) {
    this.#file = file;
    this.#vault = vault;
  }

  static async at(file: string, vault: Vault): Promise<Library> {
    const library = new Library(file, vault);
    const text = await readFile(file, "utf8").catch(() => undefined);
    if (text === undefined) return library;
    try {
      library.#servers = v.parse(v.array(Saved), JSON.parse(text));
    } catch {
      // Put aside rather than written over.
      await rename(file, `${file}.illisible`);
    }
    return library;
  }

  get isReady(): boolean {
    return this.#vault.isReady;
  }

  list(): Server[] {
    return this.#servers.map(describe);
  }

  at(address: Address): Server | undefined {
    const found = this.#servers.find(server => displayName(server.address) === displayName(address));
    return found && describe(found);
  }

  /** @param again the one it takes the place of: it keeps its name, and whatever this computer knows it by */
  async keep(server: { name: string; address: Address; trust: Trust; token: { id: string; secret: string } }, again?: string): Promise<Server> {
    const before = this.#servers.find(({ id }) => id === again), token = { id: server.token.id, hidden: this.#vault.hide(server.token.secret) };
    const saved: Saved = { id: before?.id ?? crypto.randomUUID(), name: before?.name ?? free(server.name, this.#servers.map(other => other.name)), address: server.address, trust: server.trust, token };
    if (before) {
      // Somebody else may sign in this time: the token of the first one is of no use any more.
      if (before.token.id !== token.id) await this.#withdraw(before);
      this.#letGo(before.id);
    }
    await this.#write(before ? this.#servers.map(other => (other === before ? saved : other)) : [...this.#servers, saved]);
    return describe(saved);
  }

  /** The way into a server of the list. */
  api(id: string): Api | undefined {
    const open = this.#open.get(id), saved = this.#servers.find(server => server.id === id);
    if (open || !saved) return open;
    const api = new Api(new Line(saved.address, saved.trust), byToken(saved.token.id, this.#vault.reveal(saved.token.hidden)));
    this.#open.set(id, api);
    return api;
  }

  /** Root's own way into it, closed until his password opens it. */
  root(id: string): Root {
    const api = this.api(id), known = this.#roots.get(id);
    if (!api) throw new Error(`unknown server ${id}`);
    const root = known ?? new Root(api);
    this.#roots.set(id, root);
    return root;
  }

  async rename(id: string, name: string): Promise<Server[]> {
    const others = this.#servers.filter(server => server.id !== id).map(server => server.name);
    await this.#write(this.#servers.map(server => (server.id === id ? { ...server, name: free(name, others) } : server)));
    return this.list();
  }

  /** Its token goes with it. */
  async forget(id: string): Promise<void> {
    const saved = this.#servers.find(server => server.id === id);
    if (!saved) return;
    // Once it is off the list nothing leads to it: the way there is opened before.
    this.api(id);
    await this.#write(this.#servers.filter(server => server !== saved));
    await this.#withdraw(saved);
    this.#letGo(id);
  }

  /** A server that does not answer keeps a token that nobody can use any more. */
  async #withdraw({ id, token }: Saved): Promise<void> {
    const [user = "", name = ""] = token.id.split("!");
    await this.api(id)?.call("DELETE", ["access", "users", user, "token", name]).catch(() => undefined);
  }
  #letGo(id: string): void {
    this.#open.get(id)?.close();
    this.#open.delete(id);
    this.#roots.delete(id);
  }

  async #write(servers: Saved[]): Promise<void> {
    await mkdir(dirname(this.#file), { recursive: true });
    const draft = `${this.#file}.nouveau`;
    await writeFile(draft, JSON.stringify(servers, null, 2), { mode: 0o600 });
    await rename(draft, this.#file);
    this.#servers = servers;
  }
}

function describe({ id, name, address, token }: Saved): Server {
  return { id, name, address: displayName(address), user: token.id.split("!")[0] ?? "", token: token.id };
}

/** `aris`, or `aris 2` when there is one already. */
function free(name: string, taken: string[]): string {
  const isTaken = (candidate: string) => taken.some(other => other.localeCompare(candidate, "fr", { sensitivity: "base" }) === 0);
  for (let rank = 1; ; rank += 1) {
    const candidate = rank === 1 ? name : `${name} ${rank}`;
    if (!isTaken(candidate)) return candidate;
  }
}
