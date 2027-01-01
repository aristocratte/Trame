import { Configuration, type Setting } from "../../proxmox/configuration/configuration.ts";
import { type FileState, configurationOf, keptOf, type MachineFile, valueOf } from "../file.ts";

/** A part of a machine while a window sets it up: its slot, and what will be written in it. Nothing reaches the machine before the window is confirmed. */
export class Part {
  readonly slot: string;
  readonly #configuration: Configuration;

  /** @param configuration of the machine, for a part it has: it knows how the server wrote it, and a setting that is put back is then no change */
  constructor(slot: string, configuration = new Configuration()) {
    [this.slot, this.#configuration] = [slot, configuration];
  }
  static of(slot: string, text: string): Part {
    return new Part(slot, new Configuration({ [slot]: text }, {}));
  }

  get text(): string | undefined {
    return this.#configuration.options[this.slot];
  }
  /** One of its settings, in whatever slot it has by then. */
  get<Value>(setting: (slot: string) => Setting<Value>): Value {
    return this.#configuration.get(setting(this.slot));
  }
  with<Value>(setting: (slot: string) => Setting<Value>, value: Value): Part {
    return new Part(this.slot, this.#configuration.with(setting(this.slot), value));
  }
  movedTo(slot: string): Part {
    return slot === this.slot ? this : new Part(slot, this.#configuration.withOption(this.slot, undefined).withOption(slot, this.text));
  }
}

/**
 * Takes over what a window has set up, in the place of `old` when its slot has changed.
 * For a volume that was unplugged, its `unused0` entry has to stay as it is: Proxmox forgets it by itself, and asking for its removal is asking to destroy the volume.
 */
export const plug = (file: MachineFile, part: Part, old = part.slot): void => file.edit(configuration => (old === part.slot ? configuration : configuration.withOption(old, undefined)).withOption(part.slot, part.text));
export const unplug = (file: MachineFile, slot: string): void => file.edit(configuration => configuration.withOption(slot, undefined));

/** With what is on its way out: that stays on show until it has gone, and its slot is not free before. */
export function everythingIn(state: FileState): Configuration {
  const running = valueOf(state.setup)?.current ?? new Configuration(), wanted = configurationOf(state);
  return new Configuration({ ...running.options, ...keptOf(state).options, ...wanted.options });
}
/** Brings back something on its way out, as it was. */
export const keep = (file: MachineFile, state: FileState, slot: string): void => file.edit(configuration => configuration.withOption(slot, everythingIn(state).options[slot]));

/** `planned`: added here, and made when the changes are applied. `leaving`: taken away here. `leavingAtRestart`: taken away already, but a running machine only lets go of it at its next start. */
export type Presence = "settled" | "planned" | "leaving" | "leavingAtRestart";
export function presenceOf(state: FileState, slot: string): Presence {
  const stored = keptOf(state).options[slot], running = valueOf(state.setup)?.current.options[slot];
  if (configurationOf(state).options[slot] !== undefined) return stored === undefined && running === undefined ? "planned" : "settled";
  return stored === undefined ? "leavingAtRestart" : "leaving";
}
