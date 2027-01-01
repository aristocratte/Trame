import { type Reading, reading, valueOf } from "../../machines/file.ts";
import { logOf } from "../../proxmox/calls.ts";
import { restartHost } from "../../proxmox/power.ts";
import { hasSubscription } from "../../proxmox/subscription.ts";
import { type Changelog, familiesOf, type Family, readingChangelog, readingLastSearch, readingSoftware, readingSources, readingUpdates, searchUpdates, type Software, type Sources } from "../../proxmox/updates.ts";
import { attempt } from "../../servers/link.ts";
import { explain } from "../../servers/refusal.ts";
import type { Session } from "../../servers/session.ts";
import { Store } from "../../store.ts";
import { byImportance, searchFailure } from "./words.ts";

/** How far the changelogs have been read, 0 to 1. `stuck`: none comes, the host cannot reach those who make the packages. */
export type Inspection = number | "over" | "stuck";
type State = {
  /** What matters most first. */
  families: Reading<Family[]>;
  sources: Reading<Sources>;
  software: Reading<Software>;
  lastSearch: number | undefined;
  /** By the package that leads each family, in the version that is on offer. */
  changelogs: Record<string, Reading<Changelog>>;
  inspection: Inspection;
  /** Nothing as long as nobody knows. */
  hasSubscription: boolean | undefined;
  /** What is being done: `Recherche de mises à jour`. */
  work: string | undefined;
  refusal: string | undefined;
};
export const keyOf = ([{ name, available }]: Family): string => `${name} ${available}`;

/** The updates of one host: what there is, what it is good for, and how it gets there. */
export class UpdatesDesk {
  readonly state = new Store<State>({ families: undefined, sources: undefined, software: undefined, lastSearch: undefined, changelogs: {}, inspection: 0, hasSubscription: undefined, work: undefined, refusal: undefined });
  readonly session: Session;
  readonly node: string;
  /** Tells a round of reading that another one has begun, or that nobody looks any more. */
  #round = 0;

  private constructor(session: Session, node: string) {
    [this.session, this.node] = [session, node];
  }
  static readonly #known = new WeakMap<Session, Map<string, UpdatesDesk>>();
  /** One for each host, kept as long as its server is: a changelog never changes. */
  static of(session: Session, node: string): UpdatesDesk {
    const own = UpdatesDesk.#known.get(session) ?? new Map<string, UpdatesDesk>(), desk = own.get(node) ?? new UpdatesDesk(session, node);
    UpdatesDesk.#known.set(session, own.set(node, desk));
    return desk;
  }

  #learn(news: Partial<State>): void {
    this.state.set({ ...this.state.get(), ...news });
  }
  dismiss = (): void => this.#learn({ refusal: undefined });

  async load(): Promise<void> {
    const { link } = this.session, { node } = this, kept = <Value>(old: Reading<Value>, next: Reading<Value>) => (valueOf(next) === undefined && valueOf(old) !== undefined ? old : next);
    const [families, sources, software, search, isSubscribed] = await Promise.all([
      reading(async () => byImportance(familiesOf(await readingUpdates(link, node)))), reading(() => readingSources(link, node)), reading(() => readingSoftware(link, node)), attempt(() => readingLastSearch(link, node)), hasSubscription(link, node),
    ]), before = this.state.get();
    this.#learn({ families: kept(before.families, families), sources: kept(before.sources, sources), software: kept(before.software, software), hasSubscription: isSubscribed, ...("value" in search ? { lastSearch: search.value } : {}) });
  }

  /** One after the other: the host fetches each of them from whoever makes the package. */
  async readChangelogs(): Promise<void> {
    const round = ++this.#round, families = valueOf(this.state.get().families) ?? [];
    let failures = 0;
    for (const [index, family] of families.entries()) {
      if (this.#has(family)) continue;
      // A search changes the very files they are found with.
      if (this.state.get().work) return;
      this.#learn({ inspection: index / families.length });
      await this.readChangelog(family);
      if (round !== this.#round) return;
      failures = this.#has(family) ? 0 : failures + 1;
      if (failures === 3) return this.#learn({ inspection: "stuck" });
    }
    this.#learn({ inspection: "over" });
  }
  #has = (family: Family) => valueOf(this.state.get().changelogs[keyOf(family)]) !== undefined;
  leave = (): void => void (this.#round += 1);
  async readChangelog(family: Family): Promise<void> {
    const answer = await reading(() => readingChangelog(this.session.link, this.node, family));
    this.#learn({ changelogs: { ...this.state.get().changelogs, [keyOf(family)]: answer } });
  }

  /** @returns whether it went well */
  async search(): Promise<boolean> {
    const { session, node } = this;
    let task = "";
    if (this.state.get().work) return false;
    this.#learn({ work: "Recherche de mises à jour", refusal: undefined });
    const failure = await session.run(async () => (task = await searchUpdates(session.link, node)));
    // The task itself only says that apt failed: its log knows why.
    const log = failure && task ? await attempt(() => logOf(session.link, task)) : undefined;
    await this.load();
    this.#learn({ work: undefined, refusal: failure && ((log && "value" in log && searchFailure(log.value)) || failure) });
    return !failure;
  }
  /** The terminal where they are installed goes on when its page is left. Proxmox does not install from a search that is three days old: another one comes first. */
  async install(): Promise<void> {
    if (Date.now() / 1000 - (this.state.get().lastSearch ?? 0) < 2.9 * 86_400 || (await this.search())) this.session.consoles.run(this.node, "upgrade");
  }
  leaveInstallation = (): void => this.session.consoles.leave(this.node, "upgrade");
  restart = (): Promise<void> => this.ask(() => restartHost(this.session.link, this.node));
  /** Does something that is immediate, and reads again. */
  async ask(request: () => Promise<unknown>): Promise<void> {
    this.dismiss();
    const answer = await attempt(request);
    if ("refusal" in answer) this.#learn({ refusal: explain(answer.refusal) });
    await this.load();
  }
}
