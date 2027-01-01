import { Refused } from "./walls.ts";

type Entry = Record<string, unknown> & { name: string };
const lists = new Set(["target", "match-severity", "match-field", "match-calendar", "mailto", "mailto-user", "header", "secret"]);
const given = (asked: URLSearchParams) => Object.fromEntries([...new Set(asked.keys())].filter(name => name !== "delete").map(name => [name, lists.has(name) ? asked.getAll(name) : asked.get(name)!]));
/** What a secret holds is never told again. */
const forgotten = (entry: Entry): Entry => ({ ...entry, ...(Array.isArray(entry.secret) ? { secret: entry.secret.map(text => String(text).split(",")[0]) } : {}) });

/** What a small server tells, and to whom. */
export class Notices {
  /** What has been sent as a trial. */
  readonly tried: string[] = [];
  #targets: Record<string, Entry[]> = { sendmail: [{ name: "mail-to-root", comment: "Send mails to root@pam's email address", "mailto-user": ["root@pam"], origin: "builtin" }], smtp: [], gotify: [], webhook: [] };
  #rules: Entry[] = [{ name: "default-matcher", comment: "Route all notifications to mail-to-root", mode: "all", target: ["mail-to-root"], origin: "builtin" }];
  #metrics: Record<string, unknown>[] = [];

  /** @param path after `/cluster/` @returns nothing for what it does not know */
  answer(method: string, path: string, asked: URLSearchParams): unknown {
    const [area, part, kind = "", id] = path.split("/");
    if (area === "metrics") return this.#ofMetrics(method, kind, asked);
    if (area !== "notifications") return undefined;
    if (part === "matcher-field-values") return [{ field: "type", value: "vzdump", comment: "Backup notifications" }, { field: "hostname", value: "aris" }, { field: "job-id", value: "backup-5e1f0c2a-77b1", comment: "La nuit" }, { field: "job-id", value: "backup-9c20d1f4-10aa", comment: "Complète" }];
    if (part === "matchers") return this.#change(method, this.#rules, rules => { this.#rules = rules; }, kind || undefined, asked);
    if (part === "targets") {
      if (kind === "mail-to-root") throw new Refused("could not notify via target `mail-to-root`: no address for root@pam");
      return this.tried.push(kind) && null;
    }
    if (part !== "endpoints") return undefined;
    if (!kind) return Object.keys(this.#targets).map(name => ({ name }));
    const gone = method === "DELETE" && this.#rules.find(({ target }) => (target as string[]).includes(id ?? ""));
    if (gone) throw new Refused(`cannot delete '${id}', referenced by: ${gone.name}`);
    return this.#change(method, this.#targets[kind] ?? [], targets => { this.#targets[kind] = targets; }, id, asked);
  }

  #change(method: string, entries: Entry[], keep: (entries: Entry[]) => void, id: string | undefined, asked: URLSearchParams): unknown {
    if (method === "GET") return entries.map(forgotten);
    if (method === "POST") return keep([...entries, { origin: "user-created", ...given(asked) } as unknown as Entry]), null;
    if (method === "DELETE") return keep(entries.filter(({ name }) => name !== id)), null;
    keep(entries.map(entry => {
      if (entry.name !== id) return entry;
      const next: Entry = { ...entry, ...given(asked), ...(entry.origin === "builtin" ? { origin: "modified-builtin" } : {}) };
      for (const name of asked.getAll("delete")) delete next[name];
      return next;
    }));
    return null;
  }

  #ofMetrics(method: string, id: string, asked: URLSearchParams): unknown {
    const old = this.#metrics.find(server => server.id === id);
    if (method === "GET") return id ? old : this.#metrics;
    if (method === "DELETE") return (this.#metrics = this.#metrics.filter(server => server !== old)), null;
    for (const name of asked.get("delete")?.split(",") ?? []) delete old?.[name];
    return old ? Object.assign(old, given(asked)) && null : this.#metrics.push({ id, ...given(asked) }) && null;
  }
}
