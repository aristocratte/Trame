import type { HostProgram } from "../../bridge.ts";
import { loadOf, type Machine } from "../proxmox/cluster.ts";
import type { Session } from "../servers/session.ts";
import { Store } from "../store.ts";
import { ConsoleCall, type ConsoleKind } from "./call.ts";

/** The console of one machine. What is open stays open when it is not on show, and closes when the machine goes off. @property choice the one somebody has chosen, nothing for the first that the machine offers */
export type MachineConsole = { choice: ConsoleKind | undefined; calls: Partial<Record<ConsoleKind, ConsoleCall>> };

/** The consoles of a server, each from the first time it is looked at. */
export class Consoles {
  readonly #session: Session;
  readonly #machines = new Map<number, Store<MachineConsole>>();
  readonly #shells = new Map<string, Store<ConsoleCall | undefined>>();

  constructor(session: Session) {
    this.#session = session;
    // The list of machines is a few seconds late on one that has just been started: it has to have been on to go off.
    let wasOn = new Set<number>();
    session.known.watch(() => {
      const { cluster } = session.known.get();
      if (!cluster) return;
      const isOff = (id: number) => { const machine = cluster.machines.find(machine => machine.id === id); return !machine || machine.state.is === "stopped" || machine.state.is === "template"; };
      for (const id of wasOn) if (isOff(id)) this.hangUp(id);
      wasOn = new Set(cluster.machines.filter(machine => loadOf(machine)).map(({ id }) => id));
    });
  }

  of(machine: number): Store<MachineConsole> {
    const store = this.#machines.get(machine) ?? new Store<MachineConsole>({ choice: undefined, calls: {} });
    this.#machines.set(machine, store);
    return store;
  }

  /** Takes the place of the call there was. */
  dial(machine: Machine, kind: ConsoleKind): void {
    const store = this.of(machine.id), { choice, calls } = store.get();
    calls[kind]?.hangUp();
    store.set({ choice, calls: { ...calls, [kind]: new ConsoleCall(this.#session.link, { is: kind, path: ["nodes", machine.node, machine.kind === "container" ? "lxc" : "qemu", String(machine.id)] }) } });
  }

  hangUp(machine: number): void {
    const store = this.of(machine);
    for (const call of Object.values(store.get().calls)) call.hangUp();
    store.set({ ...store.get(), calls: {} });
  }

  /** A terminal of the server itself. */
  shell(node: string, program: HostProgram): Store<ConsoleCall | undefined> {
    const key = `${node} ${program}`, store = this.#shells.get(key) ?? new Store<ConsoleCall | undefined>(undefined);
    this.#shells.set(key, store);
    return store;
  }
  run(node: string, program: HostProgram): void {
    const store = this.shell(node, program);
    store.get()?.hangUp();
    store.set(new ConsoleCall(this.#session.link, { is: "shell", node, program }));
  }

  /** Where updates are being installed. They only go on for as long as their terminal does. */
  get upgrading(): string[] {
    return [...this.#shells].filter(([key, store]) => key.endsWith(" upgrade") && store.get()?.stage.get() === "live").map(([key]) => key.split(" ")[0]!);
  }

  /** Hangs up, and forgets it. */
  leave(node: string, program: HostProgram): void {
    const store = this.shell(node, program);
    store.get()?.hangUp();
    store.set(undefined);
  }

  close(): void {
    for (const id of this.#machines.keys()) this.hangUp(id);
    for (const store of this.#shells.values()) {
      store.get()?.hangUp();
      store.set(undefined);
    }
  }
}
