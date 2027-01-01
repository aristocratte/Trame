import type { Refusal, Server } from "../../bridge.ts";
import { Consoles } from "../consoles/consoles.ts";
import { MachineFile } from "../machines/file.ts";
import { busyMachine, type Job, launch, leavesOn } from "../machines/jobs.ts";
import { addressesOf, endOf, interrupt, readingCluster, readingHost, recentTasks, unplannedMachines } from "../proxmox/calls.ts";
import { Workshop } from "../newMachine/workshop.ts";
import { type Cluster, loadOf, type Machine, recalling, type Storage, storagesWithin } from "../proxmox/cluster.ts";
import type { HostDetails } from "../proxmox/host.ts";
import { type HostOffer, readingOffer } from "../proxmox/offer.ts";
import type { Task } from "../proxmox/tasks.ts";
import type { Subject } from "../shell/place.ts";
import { Uploads } from "../storages/uploads.ts";
import { Store } from "../store.ts";
import { attempt, Link, Unread } from "./link.ts";
import { explain } from "./refusal.ts";

/** Something asked of a machine from here. It leaves when it ends well, and stays to be read when it fails. */
export type RunningJob = { id: number; job: Job; task: string | undefined; failure: string | undefined };

/** What is known of a server. Everything it said last stays there while it does not answer. */
export type Known = {
  cluster: Cluster | undefined;
  tasks: Task[];
  failure: Refusal | undefined;
  hosts: Record<string, HostDetails>;
  /** Bridges, processor models, devices: what each host has to offer to a machine. */
  offers: Record<string, HostOffer>;
  addresses: Record<number, string[]>;
  unplanned: ReadonlySet<number> | undefined;
  /** A machine does one thing at a time. */
  jobs: Record<number, RunningJob>;
  /** How many jobs have ended on a machine: what was read about it before is out of date. */
  endedJobs: Record<number, number>;
};

/** One server, kept up to date: often while somebody looks at it, now and then otherwise. */
export class Session {
  /** Another one under the same id once it has been renamed. */
  server: Server;
  readonly link: Link;
  readonly known = new Store<Known>({ cluster: undefined, tasks: [], failure: undefined, hosts: {}, offers: {}, addresses: {}, unplanned: undefined, jobs: {}, endedJobs: {} });
  readonly consoles = new Consoles(this);
  /** What is not there yet: machines, and files on their way. */
  readonly workshop = new Workshop(this);
  readonly uploads = new Uploads(this);
  readonly isOnShow = new Store(false);
  /** What the page is about. It stays so while another server is on show. */
  readonly place = new Store<Subject>({ is: "server" });
  /** What is being changed in each machine. It does not go away with the page. */
  readonly #files = new Map<number, MachineFile>();
  /** A machine that has just been turned on or off is only listed so a few seconds later. */
  #turned = new Map<number, { isOn: boolean; until: number }>();
  #rank = 0;

  constructor(server: Server) {
    this.server = server;
    this.link = new Link(server.id);
  }

  file(machine: number): MachineFile {
    const file = this.#files.get(machine) ?? new MachineFile();
    this.#files.set(machine, file);
    return file;
  }

  /** The machines with something changed and not applied. */
  get edited(): Machine[] {
    return (this.known.get().cluster?.machines ?? []).filter(({ id }) => Object.keys(this.#files.get(id)?.state.get().edits ?? {}).length);
  }

  /** Whether somebody has it before their eyes. */
  get #isWatched(): boolean {
    return this.isOnShow.get() && !document.hidden;
  }

  /** @returns what stops it */
  follow(): () => void {
    const stop = new AbortController();
    // A machine that stops by itself is told even to somebody who looks elsewhere.
    void this.#repeat(() => (this.#isWatched ? 3_000 : 15_000), () => this.refresh(), stop.signal);
    void this.#followFacts(stop.signal);
    return () => stop.abort();
  }

  #learn(news: Partial<Known>): void {
    this.known.set({ ...this.known.get(), ...news });
  }

  async refresh(): Promise<void> {
    const answer = await attempt(async () => [await readingCluster(this.link), await recentTasks(this.link)] as const);
    if ("refusal" in answer) return this.#learn({ failure: answer.refusal });
    const [cluster, tasks] = answer.value, machines = recalling(cluster, this.known.get().cluster).machines.map(machine => this.#asTurned(machine));
    const ids = new Set(machines.map(({ id }) => id));
    for (const id of this.#files.keys()) if (!ids.has(id)) this.#files.delete(id);
    this.#learn({ cluster: { ...cluster, machines }, tasks, failure: undefined });
  }

  #asTurned(machine: Machine): Machine {
    const turned = this.#turned.get(machine.id);
    if (!turned) return machine;
    if (turned.until < Date.now() || (loadOf(machine) !== undefined) === turned.isOn) {
      this.#turned.delete(machine.id);
      return machine;
    }
    return { ...machine, lock: undefined, state: turned.isOn ? { is: "running", load: { processor: 0, memory: 0, disk: undefined, uptime: 0 } } : { is: "stopped" } };
  }

  /** Apart from the state: a machine that is asked about its addresses can take seconds to answer. Every minute, and as soon as one starts or stops. */
  async #followFacts(stop: AbortSignal): Promise<void> {
    let described: string | undefined, deadline = 0;
    await this.#repeat(() => 1_000, async () => {
      // Once is enough to know its version, when nobody looks.
      if (!this.#isWatched && described !== undefined) return;
      const { cluster } = this.known.get(), running = cluster?.machines.filter(loadOf).map(({ id }) => id).join();
      if (!cluster || (running === described && Date.now() < deadline)) return;
      [described, deadline] = [running, Date.now() + 60_000];
      await this.#readFacts(cluster);
    }, stop);
  }

  async #readFacts({ nodes, machines }: Cluster): Promise<void> {
    const ask = <Value>(question: Promise<Value>, learn: (value: Value) => Partial<Known>) => question.then(value => this.#learn(learn(value))).catch(ignoreUnread);
    await Promise.all([
      this.refreshPlans(),
      ...nodes.filter(({ load }) => load).flatMap(({ id }) => [
        ask(readingHost(this.link, id), host => ({ hosts: { ...this.known.get().hosts, [id]: host } })),
        ask(readingOffer(this.link, id), offer => ({ offers: { ...this.known.get().offers, [id]: offer } })),
      ]),
      ...machines.map(machine => ask(loadOf(machine) ? addressesOf(this.link, machine) : Promise.resolve([]), found => ({ addresses: { ...this.known.get().addresses, [machine.id]: found } }))),
    ]);
  }

  /** Also once a backup job has changed. */
  refreshPlans(): Promise<void> {
    return unplannedMachines(this.link).then(unplanned => this.#learn({ unplanned })).catch(ignoreUnread);
  }

  /** Starts again at once when somebody comes back to look. */
  async #repeat(pause: () => number, work: () => Promise<void>, stop: AbortSignal): Promise<void> {
    while (!stop.aborted) {
      await work();
      await new Promise<void>(resolve => {
        const wake = () => {
          clearTimeout(timer);
          document.removeEventListener("visibilitychange", wake);
          forget();
          resolve();
        };
        const timer = setTimeout(wake, pause()), forget = this.isOnShow.watch(wake);
        document.addEventListener("visibilitychange", wake);
        stop.addEventListener("abort", wake, { once: true });
      });
    }
  }

  /** Follows a job to its end. Only cutting the power may interrupt another one. */
  async launch(job: Job, machine: Machine): Promise<boolean> {
    return this.track(job, machine, () => launch(this.link, job, machine));
  }

  /** @param begin gives the task that does it */
  async track(job: Job, machine: Machine, begin: () => Promise<string>): Promise<boolean> {
    const busy = busyMachine(job, machine.id), before = this.known.get().jobs[busy], isCut = job.is === "power" && job.action === "stop";
    if (before && !before.failure && !isCut) return false;
    const own: RunningJob = { id: ++this.#rank, job, task: undefined, failure: undefined };
    this.#setJob(busy, own);

    let isTaken = false;
    const answer = await attempt(async () => {
      const task = await begin();
      isTaken = true;
      if (this.known.get().jobs[busy]?.id === own.id) this.#setJob(busy, { ...own, task });
      await this.refresh();
      return endOf(this.link, task);
    });
    const failure = "refusal" in answer ? explain(answer.refusal) : answer.value, isOn = leavesOn(job);
    if (failure === undefined && isOn !== undefined) this.#turned.set(busy, { isOn, until: Date.now() + 12_000 });
    await this.refresh();

    const { endedJobs, jobs, cluster } = this.known.get();
    this.#learn({ endedJobs: { ...endedJobs, [busy]: (endedJobs[busy] ?? 0) + 1 } });
    // Interrupted: the machine already shows the job that took over.
    if (jobs[busy]?.id !== own.id) return failure === undefined;
    this.#setJob(busy, undefined);
    // A machine that was refused, or that could not be made, is not there to say why: the one it comes from does.
    if (failure !== undefined) this.#setJob(isTaken && cluster?.machines.some(({ id }) => id === busy) ? busy : machine.id, { ...own, failure });
    return failure === undefined;
  }

  #setJob(machine: number, job: RunningJob | undefined): void {
    const { [machine]: _, ...others } = this.known.get().jobs;
    this.#learn({ jobs: job ? { ...others, [machine]: job } : others });
  }

  dismissFailure(machine: number): void {
    if (this.known.get().jobs[machine]?.failure) this.#setJob(machine, undefined);
  }

  /** For a job that leaves the machine off. */
  async launchThenStart(job: Job, machine: Machine): Promise<void> {
    if (await this.launch(job, machine)) await this.launch({ is: "power", action: "start" }, machine);
  }

  /** Runs something that Proxmox does in a task, and says why it has not gone well. */
  async run(begin: () => Promise<string | undefined>): Promise<string | undefined> {
    const answer = await attempt(async () => {
      const task = await begin();
      return task === undefined ? undefined : endOf(this.link, task);
    });
    await this.refresh();
    return "refusal" in answer ? explain(answer.refusal) : answer.value;
  }

  interrupt = (task: string): Promise<unknown> => interrupt(this.link, task);

  /** Where something can be kept for a machine, or on a host: `backup`, `images`, `rootdir`, `iso`, `vztmpl`, `snippets`. */
  storagesFor(node: string, content: string): Storage[] {
    const { cluster } = this.known.get();
    return cluster ? storagesWithin(cluster, node, content) : [];
  }
}

function ignoreUnread(error: unknown): void {
  if (!(error instanceof Unread)) throw error;
}
