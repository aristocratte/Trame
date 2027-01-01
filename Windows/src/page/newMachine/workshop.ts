import { launch } from "../machines/jobs.ts";
import { endOf, interrupt, recentTasks, taskIn, volumesOn } from "../proxmox/calls.ts";
import type { Machine, Storage } from "../proxmox/cluster.ts";
import { type Download, fetchSystem, volumeOf } from "../proxmox/storages.ts";
import { machineOf, type Task } from "../proxmox/tasks.ts";
import { fileName, type Volume } from "../proxmox/volumes.ts";
import { attempt, type Link, Unread } from "../servers/link.ts";
import { explain } from "../servers/refusal.ts";
import type { Session } from "../servers/session.ts";
import type { Subject } from "../shell/place.ts";
import { Store } from "../store.ts";
import { Draft } from "./draft.ts";
import type { Source } from "./systems/offers.ts";
import { Configuration } from "../proxmox/configuration/configuration.ts";

/** A way to have a machine that is not there yet: what to ask of the server, and how the machine is shown meanwhile. */
export type Recipe = {
  /** As it will be, under the number it will have. */
  machine: Machine;
  /** What the server does then: `Création`. */
  title: string;
  /** Its task, as Proxmox calls it after `vz` or `qm`: `create`. */
  task: string;
  /** What it is made from, when the server may have to fetch it first. */
  source?: Source | undefined;
  /** Proxmox starts it by itself once it is made. */
  startsAfter: boolean;
  /** Returns once Proxmox has started, with the task that does it. */
  ask: (link: Link, id: number) => Promise<string>;
};
/** What one goes back to when it is given up: the form, with all that was in it, or the page where it was asked for. */
type Origin = { is: "draft"; draft: Draft } | { is: "place"; subject: Subject };

/**
 * `working`: without its task until Proxmox has taken it. `stopping`: somebody has had enough of it, and the server cleans up. `numberTaken`: somebody else has taken that number in the meantime: it has moved to the next one, and waits to be told to go on.
 * @property mayPass whether the same may go through another time: a network comes back, a storage gets some room. What is written wrong stays wrong.
 */
export type Stage = { is: "working"; step: "fetch" | "make"; task: string | undefined } | { is: "stopping" } | { is: "failed"; reason: string; mayPass: boolean } | { is: "numberTaken"; number: number; by: string };

/** @property tasks all the server has done for it so far, the last one maybe not over @property refusal why Proxmox would not interrupt it */
type MakingState = { recipe: Recipe; stage: Stage; since: number; tasks: string[]; refusal: string | undefined };

/** A machine that has been asked for, from that moment until it is there. */
export class Making {
  readonly state: Store<MakingState>;
  readonly origin: Origin;
  stop = new AbortController();

  constructor(recipe: Recipe, origin: Origin) {
    this.origin = origin;
    this.state = new Store<MakingState>({ recipe, stage: { is: "working", step: "make", task: undefined }, since: Date.now(), tasks: [], refusal: undefined });
  }

  learn(news: Partial<MakingState>): void {
    this.state.set({ ...this.state.get(), ...news, ...(news.stage ? { since: Date.now() } : {}) });
  }
  get number(): number {
    return this.state.get().recipe.machine.id;
  }
  /** Whether nothing of it is on the server, so that its number can be somebody else's. */
  get isOnlyPlanned(): boolean {
    const { stage } = this.state.get();
    return stage.is === "working" ? stage.step === "fetch" : stage.is !== "stopping";
  }
}
/** Somebody has had enough of it. */
class Stopped extends Error {}

/** The machines of a server that are not there yet: those being prepared, and those being made. @property aside others that hold something, while `draft` is on the page @property makings in the order in which they were asked for */
type WorkshopState = { draft: Draft; aside: Draft[]; makings: Making[] };

export class Workshop {
  readonly state = new Store<WorkshopState>({ draft: new Draft(), aside: [], makings: [] });
  readonly #session: Session;
  /** Asked for from here: they can be ended once nobody waits for them any more. */
  readonly #fetches = new Set<string>();
  #latestFetch: Promise<unknown> = Promise.resolve();

  constructor(session: Session) {
    this.#session = session;
    session.known.watch(() => {
      // A machine that is not on the server yet leaves its number to the one that has taken it there. What was being made until a moment ago may still be in the list.
      for (const making of this.state.get().makings) {
        const other = making.isOnlyPlanned && Date.now() - making.state.get().since > 5_000 && session.known.get().cluster?.machines.find(({ id }) => id === making.number);
        if (other) this.#makeWay(making, other);
      }
    });
  }

  #learn(news: Partial<WorkshopState>): void {
    this.state.set({ ...this.state.get(), ...news });
  }
  making(number: number): Making | undefined {
    return this.state.get().makings.find(making => making.number === number);
  }
  /** Takes the window along with a machine that is being made, unless somebody has gone elsewhere in the meantime. */
  #lead(from: number, to: Subject): void {
    const place = this.#session.place.get();
    if (place.is === "machine" && place.id === from) this.#session.place.set(to);
  }

  /** Makes the machine that was prepared: its system is fetched first when the server does not have it. The window follows. */
  async makeDraft(): Promise<void> {
    const { draft } = this.state.get(), order = await draft.order(this.#machines);
    if (!order) return;
    const { kind, startsAfter } = draft.state.get(), { machine, source } = draft;
    this.#learn({ draft: new Draft() });
    this.make({
      machine, source, startsAfter, title: "Création", task: "create",
      ask: async (link, id) => taskIn(await link.send("POST", ["nodes", machine.node, kind === "container" ? "lxc" : "qemu"], { ...order, vmid: String(id) })),
    }, { is: "draft", draft });
  }
  /** Has a machine made, and takes the window to it at once. */
  make(recipe: Recipe, origin: Origin): void {
    const making = new Making(recipe, origin);
    this.#learn({ makings: [...this.state.get().makings, making] });
    this.#session.place.set({ is: "machine", id: making.number, tab: "summary" });
    void this.proceed(making);
  }
  /** A machine that is gone comes back from its backup, under its own number. Nothing for a file whose name does not say what kind of machine it holds. */
  recipeFor(backup: Volume, storage: Storage): Recipe | undefined {
    const kind = /vzdump-lxc-|:backup\/ct\//.test(backup.id) ? "container" : /vzdump-qemu-|:backup\/vm\//.test(backup.id) ? "virtualMachine" : undefined, id = backup.machine;
    if (backup.content !== "backup" || !kind || id === undefined) return undefined;
    // Its notes most often start with its name.
    const machine: Machine = { id, node: storage.node, kind, name: backup.notes.split(/\s+/)[0] || `Machine ${id}`, state: { is: "stopped" }, limits: { cores: 0, memory: 0, disk: 0 }, tags: [], lock: undefined };
    // Nobody else has its addresses any more.
    return { machine, title: "Restauration", task: "restore", startsAfter: false, ask: (link, id) => launch(link, { is: "restoreBackup", backup: backup.id, beside: { id, keepsAddresses: true }, changes: {} }, { ...machine, id }) };
  }

  get #machines(): Machine[] {
    return this.#session.known.get().cluster?.machines ?? [];
  }

  /** Goes on where it stopped: what is there already is not fetched again. */
  async proceed(making: Making): Promise<void> {
    making.stop = new AbortController();
    try {
      const { recipe } = making.state.get();
      if (recipe.source?.is === "download") await this.#fetch(making, recipe.source.download, recipe.source.storage);
      await this.#make(making);
    } catch (error) {
      if (error instanceof Stopped || making.stop.signal.aborted) return;
      if (!(error instanceof Unread)) throw error;
      if (making.state.get().stage.is === "stopping") return this.giveUp(making);
      await this.#stumble(making, error);
      return;
    }
    await this.#finish(making);
  }

  async #fetch(making: Making, download: Download, storage: Storage): Promise<void> {
    making.learn({ stage: { is: "working", step: "fetch", task: undefined } });
    const task = await this.fetching(download, storage);
    if (!task) return;
    // Somebody may have had enough of it while Proxmox was being asked.
    if (making.stop.signal.aborted) {
      await this.#letGo(task);
      throw new Stopped();
    }
    making.learn({ tasks: [...making.state.get().tasks, task], stage: { is: "working", step: "fetch", task } });
    await this.#end(task);
    if (making.stop.signal.aborted) throw new Stopped();
  }

  async #make(making: Making): Promise<void> {
    const { link } = this.#session, { recipe } = making.state.get(), before = new Set(this.#session.known.get().tasks.map(({ id }) => id)), isIt = (task: Task) => !before.has(task.id) && machineOf(task) === making.number && task.kind.endsWith(recipe.task);
    making.learn({ stage: { is: "working", step: "make", task: undefined } });
    let task: string;
    try {
      task = await recipe.ask(link, making.number);
    } catch (error) {
      if (!(error instanceof Unread) || error.refusal.kind !== "unreachable") throw error;
      // It may have gone through, and the answer alone been lost.
      const found = (await attempt(() => recentTasks(link)).then(answer => ("value" in answer ? answer.value : []))).find(isIt);
      if (!found) throw error;
      task = found.id;
    }
    making.learn({ tasks: [...making.state.get().tasks, task] });
    if (making.state.get().stage.is === "stopping") await this.#interrupt(making, task);
    else making.learn({ stage: { is: "working", step: "make", task } });
    await this.#session.refresh();
    await this.#end(task);
  }

  async #end(task: string): Promise<void> {
    const failure = await endOf(this.#session.link, task);
    if (failure !== undefined) throw new Unread({ kind: "rejected", message: failure });
  }

  async #stumble(making: Making, error: Unread): Promise<void> {
    const { stage } = making.state.get();
    if (stage.is === "working" && stage.step === "make" && !stage.task) {
      // Turned down at once. Proxmox has several ways to say that a number is taken, and one list of machines.
      await this.#session.refresh();
      const other = this.#machines.find(({ id }) => id === making.number);
      if (other) return this.#makeWay(making, other);
    }
    making.learn({ stage: { is: "failed", reason: explain(error.refusal), mayPass: !error.message.startsWith("Parameter verification failed") } });
  }

  #makeWay(making: Making, other: Machine): void {
    making.stop.abort();
    const before = making.number, { recipe } = making.state.get(), taken = new Set(this.#machines.map(({ id }) => id));
    let next = before + 1;
    while (taken.has(next)) next += 1;
    if (making.origin.is === "draft") making.origin.draft.learn({ number: String(next) });
    making.learn({ recipe: { ...recipe, machine: { ...recipe.machine, id: next } }, stage: { is: "numberTaken", number: before, by: other.name } });
    this.#learn({});
    this.#lead(before, { is: "machine", id: next, tab: "summary" });
  }

  /** The machine is there: from now on it is one like any other. */
  async #finish(making: Making): Promise<void> {
    const { machine, startsAfter } = making.state.get().recipe, since = Date.now() / 1000 - 5;
    await this.#session.refresh();
    this.#learn({ makings: this.state.get().makings.filter(other => other !== making) });
    this.#lead(machine.id, { is: "machine", id: machine.id, tab: startsAfter ? "console" : "summary" });
    if (startsAfter) await this.#session.track({ is: "power", action: "start" }, machine, () => this.#startOf(machine.id, since));
  }
  /** Proxmox starts it in a task of its own: the one that makes it ends well even when the machine does not start. */
  async #startOf(id: number, since: number): Promise<string> {
    for (let round = 0; round < 20; round += 1) {
      const task = (await recentTasks(this.#session.link)).find(task => machineOf(task) === id && /^(vz|qm)start$/.test(task.kind) && task.startedAt >= since);
      if (task) return task.id;
      await new Promise(resolve => setTimeout(resolve, 500));
    }
    throw new Unread({ kind: "rejected", message: "Proxmox ne l’a pas démarrée." });
  }

  /** Ends what is under way. What was filled in comes back once nothing is left of the machine. */
  async stop(making: Making): Promise<void> {
    const { stage } = making.state.get();
    if (stage.is !== "working") return;
    if (stage.step === "fetch") {
      making.stop.abort();
      this.giveUp(making);
      if (stage.task) await this.#letGo(stage.task);
      return;
    }
    // Without its task, it ends as soon as it has begun.
    making.learn({ stage: { is: "stopping" }, refusal: undefined });
    if (stage.task) await this.#interrupt(making, stage.task);
  }
  async #interrupt(making: Making, task: string): Promise<void> {
    const answer = await attempt(() => interrupt(this.#session.link, task));
    // It goes on.
    if ("refusal" in answer && making.state.get().stage.is === "stopping") making.learn({ stage: { is: "working", step: "make", task }, refusal: explain(answer.refusal) });
  }
  /** Goes back to where it was asked for. */
  giveUp(making: Making): void {
    const { origin, number } = making, place = this.#session.place.get(), isHere = place.is === "machine" && place.id === number;
    this.#learn({ makings: this.state.get().makings.filter(other => other !== making) });
    if (origin.is === "place") return this.#lead(number, origin.subject);
    // Somebody who has gone elsewhere may be filling in another one.
    if (!isHere) return this.#learn({ aside: [...this.state.get().aside, origin.draft] });
    this.bringForward(origin.draft);
    this.#lead(number, { is: "newMachine", tab: "summary" });
  }

  /** The task that brings a system: one that is under way, wherever it was asked for, or a new one. Nothing when the system is there. The server fetches each of them once, however many machines wait for it. */
  fetching(download: Download, storage: Storage): Promise<string | undefined> {
    const { link, known } = this.#session, volume = volumeOf(download, storage);
    // One at a time: the next one finds what this one has started.
    const request = this.#latestFetch.then(async () => {
      // Proxmox would not write over it.
      if ((await volumesOn(link, storage)).some(({ id }) => id === volume)) return undefined;
      // Proxmox only says the name of the file, not which storage it goes to.
      const running = known.get().tasks.find(task => !task.outcome && task.kind === "download" && task.id.split(":")[1] === storage.node && task.subject === fileName(volume));
      if (running) return running.id;
      const task = await fetchSystem(link, download, storage);
      this.#fetches.add(task);
      await this.#session.refresh();
      return task;
    });
    this.#latestFetch = request.catch(() => undefined);
    return request;
  }
  /** Ends a download that nobody waits for any more, unless it was asked for elsewhere. */
  async #letGo(task: string): Promise<void> {
    const isAwaited = this.state.get().makings.some(making => { const { stage } = making.state.get(); return stage.is === "working" && stage.task === task; });
    if (!isAwaited && this.#fetches.delete(task)) await attempt(() => interrupt(this.#session.link, task));
  }

  /** Starts another one from a system that is there. What was being prepared is set aside. */
  prepare(system: Volume, node: string): void {
    const { draft, aside } = this.state.get(), next = new Draft();
    next.change(system.content === "vztmpl" ? "container" : "virtualMachine");
    next.learn({ node });
    // Its page proposes the options that go with it.
    next.begin({ is: "stored", volume: system.id }, new Configuration());
    this.#learn({ draft: next, aside: draft.isWorthKeeping ? [...aside, draft] : aside });
    this.#session.place.set({ is: "newMachine", tab: "summary" });
  }
  /** Puts one that was set aside on the page. */
  bringForward(other: Draft): void {
    const { draft, aside } = this.state.get(), rest = aside.filter(draft => draft !== other);
    this.#learn({ draft: other, aside: draft !== other && draft.isWorthKeeping ? [...rest, draft] : rest });
  }
  drop(other: Draft): void {
    const { draft, aside } = this.state.get();
    this.#learn(other === draft ? { draft: new Draft() } : { aside: aside.filter(draft => draft !== other) });
  }
}
