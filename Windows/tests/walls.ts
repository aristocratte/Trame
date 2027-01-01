type Options = Record<string, string>;
type Wall = { options: Options; rules: Options[]; aliases: Options[]; sets: { name: string; comment?: string; entries: Options[] }[]; log: string[] };

const wall = (more: Partial<Wall> = {}): Wall => ({ options: {}, rules: [], aliases: [], sets: [], log: [], ...more });
/** Proxmox gives one with every answer, and compares it when something changes. */
const digestOf = (part: unknown) => { let sum = 7; for (const letter of JSON.stringify(part)) sum = (sum * 31 + letter.charCodeAt(0)) >>> 0; return sum.toString(16); };
const ownDigests = (entries: object[]) => entries.map(entry => ({ ...entry, digest: digestOf(entries) }));
const given = (asked: URLSearchParams): Options => Object.fromEntries([...asked].filter(([name]) => !["digest", "delete", "moveto", "rename", "force"].includes(name)));
/** Proxmox answers nothing to what it has done. */
const done = (_: unknown): null => null;
export class Refused extends Error {}

/** The firewalls of a small server: what they answer, and what becomes of them. */
export class Walls {
  readonly #walls = new Map<string, Wall>([
    ["/cluster", wall({ options: { enable: "1" }, aliases: [{ name: "bureau", cidr: "192.168.1.42", comment: "Le fixe" }], sets: [{ name: "management", entries: [{ cidr: "192.168.1.0/24" }] }] })],
    ["/nodes/aris", wall({ log: ["0 5 - 31/Dec/2026:14:39:51 +0100 starting pvefw logger"] })],
    ["/nodes/aris/lxc/109", wall({
      options: { enable: "1", log_level_in: "info" },
      rules: [{ type: "in", action: "ACCEPT", macro: "SSH", source: "dc/bureau", enable: "1" }, { type: "in", action: "ACCEPT", macro: "HTTPS", enable: "1", comment: "Le site" }, { type: "in", action: "DROP", proto: "tcp", dport: "3306", enable: "0", log: "info" }, { type: "out", action: "REJECT", dest: "+jeux", enable: "1" }],
      sets: [{ name: "jeux", comment: "Consoles du salon", entries: [{ cidr: "192.168.1.60" }, { cidr: "192.168.1.61", nomatch: "1" }] }],
      log: [..."abcdef"].map((_, index) => `109 6 veth109i0-IN 31/Dec/2026:14:39:5${index} +0100 policy DROP: IN=fwbr109i0 OUT=fwbr109i0 SRC=192.168.1.${index < 4 ? 20 : 74} DST=192.168.1.90 LEN=60 PROTO=TCP SPT=51234 DPT=${index < 4 ? 22 : 8080} SEQ=1`),
    })],
  ]);
  readonly #groups = new Map<string, { comment: string; rules: Options[] }>([["web", { comment: "Sites", rules: [{ type: "in", action: "ACCEPT", macro: "HTTP", enable: "1" }, { type: "in", action: "ACCEPT", macro: "HTTPS", enable: "1" }] }]]);

  /** @param place `/cluster`, `/nodes/aris`, `/nodes/aris/lxc/109` */
  answer(method: string, place: string, part: string, asked: URLSearchParams): unknown {
    const own = this.#walls.get(place) ?? wall(), [kind = "", name, ...rest] = part.split("/").map(decodeURIComponent);
    this.#walls.set(place, own);
    const guard = (entries: unknown) => { if (asked.has("digest") && asked.get("digest") !== digestOf(entries)) throw new Refused("detected modified configuration - file changed by other user? Try again."); };
    switch (kind) {
      case "options":
        if (method === "GET") return { ...own.options, digest: digestOf(own.options) };
        guard(own.options);
        for (const option of asked.get("delete")?.split(",") ?? []) delete own.options[option];
        return Object.assign(own.options, given(asked)) && null;
      case "macros": return [["SSH", "Secure shell traffic"], ["HTTP", "Hypertext Transfer Protocol (WWW)"], ["HTTPS", "Hypertext Transfer Protocol (WWW) over SSL"], ["Ping", "ICMP echo request"], ["DNS", "Domain Name System traffic (upd and tcp)"], ["RDP", "Microsoft Remote Desktop Protocol traffic"], ["MySQL", "MySQL server"], ["PostgreSQL", "PostgreSQL server"], ["SMB", "Microsoft SMB traffic"]].map(([macro, descr]) => ({ macro, descr }));
      case "rules": return this.#ofRules(method, own, name, asked, guard);
      case "groups": {
        const group = this.#groups.get(name ?? "");
        if (!name && method === "GET") return [...this.#groups].map(([group, { comment }]) => ({ group, comment, digest: digestOf([...this.#groups.keys()]) }));
        if (!name) {
          const wanted = asked.get("group")!, old = asked.get("rename"), kept = this.#groups.get(old ?? "");
          if (old) this.#groups.delete(old);
          return this.#groups.set(wanted, { comment: asked.get("comment") ?? "", rules: kept?.rules ?? [] }) && null;
        }
        if (!group) return undefined;
        if (!rest[0] && method === "DELETE") { if (group.rules.length) throw new Refused("Security group is not empty"); return done(this.#groups.delete(name)); }
        return this.#ofRules(method, group, rest[0], asked, guard);
      }
      case "aliases": {
        if (!name) return method === "GET" ? ownDigests(own.aliases) : own.aliases.push(given(asked)) && null;
        guard(own.aliases);
        const alias = own.aliases.find(alias => alias.name === name)!;
        if (method === "DELETE") own.aliases.splice(own.aliases.indexOf(alias), 1);
        else Object.assign(alias, given(asked), asked.has("rename") ? { name: asked.get("rename") } : {});
        return null;
      }
      case "ipset": {
        if (!name && method === "GET") return ownDigests(own.sets.map(({ name, comment }) => ({ name, ...(comment ? { comment } : {}) })));
        if (!name) {
          const old = own.sets.find(({ name }) => name === asked.get("rename")), news = { name: asked.get("name")!, comment: asked.get("comment") ?? "" };
          return old ? Object.assign(old, news) && null : own.sets.push({ ...news, entries: [] }) && null;
        }
        const set = own.sets.find(set => set.name === name)!, address = rest.join("/");
        if (!address && method === "GET") return ownDigests(set.entries);
        if (!address && method === "DELETE") return done(own.sets.splice(own.sets.indexOf(set), 1));
        if (method === "POST") return set.entries.push(given(asked)) && null;
        return done(set.entries.splice(set.entries.findIndex(({ cidr }) => cidr === address), 1));
      }
      case "log": {
        const start = Number(asked.get("start") ?? 0), lines = own.log.slice(start, start + Number(asked.get("limit") ?? 50));
        return lines.length ? lines.map((t, index) => ({ n: start + index + 1, t })) : [{ n: 1, t: "no content" }];
      }
      default: return undefined;
    }
  }

  #ofRules(method: string, own: { rules: Options[] }, place: string | undefined, asked: URLSearchParams, guard: (entries: unknown) => void): unknown {
    if (place === undefined && method === "GET") return ownDigests(own.rules).map((rule, pos) => ({ ...rule, pos }));
    if (place === undefined) return own.rules.unshift(given(asked)) && null;
    const index = Number(place), rule = own.rules[index]!;
    guard(own.rules);
    if (method === "DELETE") own.rules.splice(index, 1);
    else if (asked.has("moveto")) {
      const to = Number(asked.get("moveto"));
      own.rules.splice(index, 1);
      own.rules.splice(to > index ? to - 1 : to, 0, rule);
    } else {
      for (const name of asked.get("delete")?.split(",") ?? []) delete rule[name];
      Object.assign(rule, given(asked));
    }
    return null;
  }
}
