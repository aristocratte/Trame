import { Fields } from "./fields.ts";
import { layoutOf, settled } from "./layout.ts";

type Options = Readonly<Record<string, string>>;

/** One thing that can be set: where it is written, and what it means when it is not. */
export type Setting<Value> = {
  /** `onboot`, `agent.enabled`, `net0.bridge`. */
  id: string;
  /** The option it is written in: `agent`. */
  option: string;
  read: (configuration: Configuration) => Value;
  write: (configuration: Configuration, value: Value) => Configuration;
};

/**
 * Options as Proxmox stores them, one text each: `cores` is `4`, `net0` is `virtio=…,bridge=vmbr0`.
 * Used for a machine and for its firewall. Options nobody here knows stay in it: changing one never loses another.
 */
export class Configuration {
  readonly options: Options;
  /** As they were at first. A setting put back to what it was is written as it was, or it would still look changed. */
  readonly found: Options;

  constructor(options: Options = {}, found: Options = options) {
    this.options = options;
    this.found = found;
  }

  get<Value>(setting: Setting<Value>): Value {
    return setting.read(this);
  }

  with<Value>(setting: Setting<Value>, value: Value): Configuration {
    return setting.write(this, value);
  }

  /** An option as a whole, to add or take away a disk, a card or a device. Without a text, it goes away. */
  withOption(option: string, text: string | undefined): Configuration {
    const { [option]: _, ...others } = this.options;
    return new Configuration(text === undefined ? others : { ...others, [option]: text }, this.found);
  }

  /** Changes the values of one option. When they say again what was found, so does its text: nothing is left to send. */
  edit(option: string, change: (fields: Fields, found: Fields) => Fields | undefined): Configuration {
    const before = Fields.read(this.found[option]), layout = layoutOf(option);
    let fields = change(Fields.read(this.options[option]), before);
    if (fields && !fields.matches(before) && layout) fields = settled(layout, fields);
    const isSame = fields ? fields.matches(before) : before.isEmpty;
    return this.withOption(option, isSame ? this.found[option] : !fields || fields.isEmpty ? undefined : fields.text);
  }

  /** The numbered options of a family, in order: `net0`, `net2`, `net10`. */
  slots(family: string): string[] {
    return Object.keys(this.options)
      .flatMap(option => (option.startsWith(family) && /^\d+$/.test(option.slice(family.length)) ? Number(option.slice(family.length)) : []))
      .sort((a, b) => a - b)
      .map(rank => `${family}${rank}`);
  }

  /** The first option of a family that nothing uses: `net1`. */
  freeSlot(family: string, below: number): string | undefined {
    return Array.from({ length: below }, (_, rank) => `${family}${rank}`).find(slot => this.options[slot] === undefined);
  }
}
