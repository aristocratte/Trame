import type { Setting } from "./configuration.ts";
import { Fields } from "./fields.ts";
import { layoutOf, mainOf, withMain } from "./layout.ts";

/** How a value is spelled in the text of an option. Nothing is read from a text that makes no sense, nothing is written when there is nothing to say. */
export type Spelling<Value> = { read: (text: string) => Value | undefined; write: (value: Value) => string | undefined };

const truths: Record<string, boolean> = { 1: true, on: true, yes: true, true: true, 0: false, off: false, no: false, false: false };
const mebibyte = 1024 ** 2;
const isWhole = (text: string) => /^-?\d+$/.test(text);
const positive = (text: string): number | null | undefined => (Number.isNaN(Number(text)) ? undefined : Number(text) > 0 ? Number(text) : null);

export const spellings = {
  flag: { read: text => truths[text.toLowerCase()], write: value => (value ? "1" : "0") } satisfies Spelling<boolean>,
  /** For an option that forbids what the setting allows: `no-debug=1`. */
  ban: { read: text => (truths[text.toLowerCase()] === undefined ? undefined : !truths[text.toLowerCase()]), write: value => (value ? "0" : "1") } satisfies Spelling<boolean>,
  maybeFlag: { read: text => truths[text.toLowerCase()], write: value => (value === null ? undefined : value ? "1" : "0") } satisfies Spelling<boolean | null>,
  text: { read: text => text, write: value => value || undefined } satisfies Spelling<string>,
  /** For what Proxmox wants escaped inside the option itself. */
  encoded: { read: text => unescaped(text), write: value => (value ? encodeURIComponent(value).replace(/[!'()*]/g, letter => `%${letter.charCodeAt(0).toString(16).toUpperCase()}`) : undefined) } satisfies Spelling<string>,
  count: { read: text => (isWhole(text) ? Number(text) : undefined), write: String } satisfies Spelling<number>,
  maybeCount: { read: text => (isWhole(text) ? Number(text) : undefined), write: value => (value === null ? undefined : String(value)) } satisfies Spelling<number | null>,
  /** The most of something, nothing for as much as it wants. Proxmox also writes that as `0`. */
  limit: { read: positive, write: value => (value && value > 0 ? String(Math.round(value * 1000) / 1000) : undefined) } satisfies Spelling<number | null>,
  /** For what is counted, like operations per second. */
  wholeLimit: { read: positive, write: value => (value && value > 0 ? String(Math.round(value)) : undefined) } satisfies Spelling<number | null>,
  /** Bytes here, MiB there. */
  mebibytes: { read: text => (isWhole(text) ? Number(text) * mebibyte : undefined), write: value => String(Math.floor(value / mebibyte)) } satisfies Spelling<number>,
  maybeMebibytes: { read: text => (isWhole(text) ? Number(text) * mebibyte : undefined), write: value => (value === null ? undefined : String(Math.floor(value / mebibyte))) } satisfies Spelling<number | null>,
  /** Written with one separator, read with any of those Proxmox takes. */
  list: (separator: string): Spelling<string[]> => ({ read: text => text.split(/[,;\0\s]+/).filter(Boolean), write: values => (values.length ? values.join(separator) : undefined) }),
};

function unescaped(text: string): string {
  try {
    return decodeURIComponent(text);
  } catch {
    return text;
  }
}

/** The usual value is not written down, and one that says what was found keeps its spelling: nothing is left to send. */
function spell<Value>({ read, write }: Spelling<Value>, fallback: Value, value: Value, found: string | undefined): string | undefined {
  const wanted = write(value), usual = write(fallback), before = found === undefined ? undefined : read(found);
  if (wanted === (before === undefined ? usual : write(before))) return found;
  return wanted === usual ? undefined : wanted;
}

const understood = <Value>({ read }: Spelling<Value>, fallback: Value, text: string | undefined): Value => (text === undefined ? undefined : read(text)) ?? fallback;

/** The text is the value: `cores: 4`. */
export const whole = <Value>(option: string, fallback: Value, spelling: Spelling<Value>): Setting<Value> => ({
  id: option, option,
  read: ({ options }) => understood(spelling, fallback, options[option]),
  write: (configuration, value) => configuration.withOption(option, spell(spelling, fallback, value, configuration.found[option])),
});

/** Under its name, `firewall=1` in `net0`, or under another one Proxmox takes for the same thing. */
export function field<Value>(option: string, name: string, fallback: Value, spelling: Spelling<Value>, others: string[] = []): Setting<Value> {
  const names = [name, ...others];
  return {
    id: `${option}.${name}`, option,
    read: ({ options }) => {
      const fields = Fields.read(options[option]);
      return understood(spelling, fallback, names.map(name => fields.get(name)).find(text => text !== undefined));
    },
    write: (configuration, value) => configuration.edit(option, (fields, found) => {
      const used = names.find(name => fields.get(name) !== undefined) ?? names.find(name => found.get(name) !== undefined) ?? name;
      return fields.with(used, spell(spelling, fallback, value, found.get(used)));
    }),
  };
}

/** The value the option is about, see `Layout`: `host` in `cpu: host,flags=+aes`. */
export function main<Value>(option: string, fallback: Value, spelling: Spelling<Value>): Setting<Value> {
  const layout = layoutOf(option);
  if (!layout) throw new Error(`${option} has no main value`);
  return {
    id: `${option}.${layout.main[0] ?? ""}`, option,
    read: ({ options }) => understood(spelling, fallback, mainOf(layout, Fields.read(options[option]))),
    write: (configuration, value) => configuration.edit(option, (fields, found) => {
      const text = spell(spelling, fallback, value, mainOf(layout, found));
      return withMain(layout, fields, text === undefined && layout.need.is === "permanent" && !found.isEmpty ? spelling.write(value) : text, found);
    }),
  };
}
