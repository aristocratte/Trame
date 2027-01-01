import type { Parameters } from "../../bridge.ts";
import { endOf, pathOf, tasksOf } from "../proxmox/calls.ts";
import type { Machine, Storage } from "../proxmox/cluster.ts";
import { type Change, changeBetween, optionsIn } from "../proxmox/configuration/change.ts";
import { Configuration, type Setting } from "../proxmox/configuration/configuration.ts";
import { isHiddenPassword } from "../proxmox/configuration/settings.ts";
import { readSetup, type Setup } from "../proxmox/setup.ts";
import { readSnapshots, type Snapshot } from "../proxmox/snapshots.ts";
import type { Task } from "../proxmox/tasks.ts";
import { readVolumes, type Volume } from "../proxmox/volumes.ts";
import { attempt, type Link } from "../servers/link.ts";
import { explain } from "../servers/refusal.ts";
import { Store } from "../store.ts";

/** Something that is being read: nothing yet, what was found, or why it was not. */
export type Reading<Value> = { value: Value } | { failure: string } | undefined;
export const valueOf = <Value>(reading: Reading<Value>): Value | undefined => (reading && "value" in reading ? reading.value : undefined);
export const failureOf = (reading: Reading<unknown>): string | undefined => (reading && "failure" in reading ? reading.failure : undefined);

export async function reading<Value>(ask: () => Promise<Value>): Promise<Reading<Value>> {
  const answer = await attempt(ask);
  return "value" in answer ? answer : { failure: explain(answer.refusal) };
}

export type Backup = { volume: Volume; storage: Storage };

export type FileState = {
  setup: Reading<Setup>;
  snapshots: Reading<Snapshot[]>;
  /** Newest first, wherever they are. */
  backups: Reading<Backup[]>;
  tasks: Reading<Task[]>;
  /** Only the options that differ from the server, nothing for one that goes away. Kept apart from what was read: a change made elsewhere is not undone by ours. */
  edits: Record<string, string | undefined>;
  /** How many times everything was put back: what is half typed goes with it. */
  discards: number;
  isApplying: boolean;
  /** Why the last change was turned down. */
  refusal: string | undefined;
};

export type Standing = "settled" | "edited" | "waiting";

/** What Proxmox keeps about one machine, and what the person is changing in it. Edits stay here until they are applied together: nothing reaches the server before that. */
export class MachineFile {
  readonly state: Store<FileState>;
  /** The machine is still to be made: nothing of it is on the server. */
  readonly isPlan: boolean;

  constructor(plan?: Configuration) {
    const nothing = new Configuration();
    this.isPlan = plan !== undefined;
    this.state = new Store<FileState>({
      setup: plan && { value: { current: nothing, next: nothing, digest: "" } }, snapshots: undefined, backups: undefined, tasks: undefined, edits: { ...plan?.options }, discards: 0, isApplying: false, refusal: undefined,
    });
  }

  #learn(news: Partial<FileState>): void {
    this.state.set({ ...this.state.get(), ...news });
  }

  /** With the edits: what the machine will be once they are applied. */
  get configuration(): Configuration {
    return configurationOf(this.state.get());
  }

  set<Value>(setting: Setting<Value>, value: Value): void {
    this.edit(configuration => configuration.with(setting, value));
  }

  edit(change: (configuration: Configuration) => Configuration): void {
    const base = valueOf(this.state.get().setup)?.next;
    if (!base) return;
    const wanted = change(this.configuration);
    // Nothing to compare a plan with. And a change leaves out what is settled for good once a machine is made, like `unprivileged`: here it is still open.
    if (this.isPlan) return this.#learn({ edits: { ...wanted.options } });
    this.#learn({ edits: Object.fromEntries(optionsIn(changeBetween(base, wanted)).map(option => [option, wanted.options[option]])) });
  }

  discard(): void {
    this.#learn({ edits: {}, refusal: undefined, discards: this.state.get().discards + 1 });
  }

  async apply(link: Link, machine: Machine, storages: Storage[]): Promise<void> {
    if (await this.#send(link, machine, this.configuration)) this.#learn({ edits: {}, refusal: undefined });
    await this.load(link, machine, storages);
  }

  /** Sends one setting at once, and leaves what is being prepared here as it is. */
  async setNow<Value>(link: Link, machine: Machine, storages: Storage[], setting: Setting<Value>, value: Value): Promise<boolean> {
    const base = valueOf(this.state.get().setup)?.next, isDone = base !== undefined && (await this.#send(link, machine, base.with(setting, value)));
    if (isDone) {
      const { [setting.option]: _, ...edits } = this.state.get().edits;
      this.#learn({ edits });
    }
    await this.load(link, machine, storages);
    return isDone;
  }

  async #send(link: Link, machine: Machine, wanted: Configuration): Promise<boolean> {
    const { isApplying, setup } = this.state.get(), known = valueOf(setup);
    if (isApplying || !known) return false;
    this.#learn({ isApplying: true });
    const answer = await attempt(async () => {
      const task = await apply(link, machine, changeBetween(known.next, wanted), known.digest);
      return task === undefined ? undefined : endOf(link, task);
    });
    const refusal = "refusal" in answer ? explain(answer.refusal) : answer.value;
    this.#learn({ isApplying: false, refusal });
    return refusal === undefined;
  }

  /** @param storages where its backups can be */
  async load(link: Link, machine: Machine, storages: Storage[]): Promise<void> {
    const path = pathOf(machine);
    const [setup, snapshots, tasks, backups] = await Promise.all([
      reading(() => link.get([...path, "pending"], readSetup)),
      reading(() => link.get([...path, "snapshot"], readSnapshots)),
      reading(() => tasksOf(link, machine)),
      reading(async () => {
        const found = await Promise.all(storages.map(async storage => (await link.get(["nodes", machine.node, "storage", storage.name, "content"], readVolumes, { content: "backup", vmid: String(machine.id) })).filter(({ machine: owner }) => owner === machine.id).map(volume => ({ volume, storage }))));
        return found.flat().sort((a, b) => (b.volume.createdAt ?? 0) - (a.volume.createdAt ?? 0));
      }),
    ]);
    this.#learn({ setup, snapshots, tasks, backups });
  }
}

export const configurationOf = ({ setup, edits }: FileState): Configuration =>
  Object.entries(edits).reduce((configuration, [option, text]) => configuration.withOption(option, text), valueOf(setup)?.next ?? new Configuration());

/** What the server has, whatever is being changed. */
export const keptOf = ({ setup }: FileState): Configuration => valueOf(setup)?.next ?? new Configuration();

/** The options that a running machine will only take at its next start. */
export function waitingOptions({ setup }: FileState): string[] {
  const known = valueOf(setup);
  return known ? optionsIn(changeBetween(known.current, known.next)) : [];
}

/** `cpu` holds six settings: only the one that was changed says so. Without a setting, the option as a whole. */
export function standingOf(state: FileState, option: string, setting?: Setting<unknown>): Standing {
  const known = valueOf(state.setup), isEdited = option in state.edits, isWaiting = waitingOptions(state).includes(option);
  if (!setting || setting.id === option || !known) return isEdited ? "edited" : isWaiting ? "waiting" : "settled";
  const differs = (one: Configuration, other: Configuration) => JSON.stringify(setting.read(one)) !== JSON.stringify(setting.read(other));
  if (isEdited && differs(configurationOf(state), known.next)) return "edited";
  return isWaiting && differs(known.current, known.next) ? "waiting" : "settled";
}

/** Applies at once, except what a running machine can only take at its next start. Returns the task that does it, when Proxmox needs time: creating a disk, for example. */
async function apply(link: Link, machine: Machine, change: Change, digest: string): Promise<string | undefined> {
  if (optionsIn(change).length === 0) return undefined;
  const path = [...pathOf(machine), "config"], listed = (options: string[]): Parameters => (options.length ? { delete: options.join(",") } : {});
  if (machine.kind === "virtualMachine") {
    const { cipassword, ...values } = change.values;
    // The password in use is not known, only that somebody wants it back.
    const password: Parameters = cipassword === undefined ? {} : isHiddenPassword(cipassword) ? { revert: "cipassword" } : { cipassword };
    // Seconds left to the job before Proxmox answers with it. Most are over by then, and tell at once what went wrong.
    const task = await link.send("POST", path, { ...values, ...password, ...listed(change.removals), digest, background_delay: "3" });
    return typeof task === "string" ? task : undefined;
  }
  let parameters: Parameters = { ...change.values, ...listed(change.removals), digest };
  if (change.removals.length) {
    // There, `delete` leaves a value that waits for a restart, which would come back then. `revert` takes it out, and Proxmox refuses both at once.
    const { current, next } = await link.get([...pathOf(machine), "pending"], readSetup);
    const waiting = change.removals.filter(option => current.options[option] !== next.options[option]), replaced = waiting.filter(option => current.options[option] !== undefined);
    if (replaced.length) await link.send("PUT", path, { revert: replaced.join(","), digest });
    const reverted = waiting.filter(option => !replaced.includes(option));
    // Once something was put back, the digest is no longer the same.
    parameters = { ...change.values, ...(reverted.length ? { revert: reverted.join(",") } : {}), ...listed(change.removals.filter(option => !waiting.includes(option) || replaced.includes(option))), ...(replaced.length ? {} : { digest }) };
  }
  await link.send("PUT", path, parameters);
  return undefined;
}
