import type { Carried } from "../../bridge.ts";

/** The options of a target, of a rule or of a metric server, as Proxmox writes them: some have several values, each sent on its own. One without any is not set. */
export type Options = Record<string, string[]>;
type Value = string | number | null | undefined | false | string[];
export const optionsFrom = (values: Record<string, Value>): Options =>
  Object.fromEntries(Object.entries(values).map(([name, value]): [string, string[]] => [name, Array.isArray(value) ? value : value === null || value === undefined || value === false || value === "" ? [] : [String(value)]]).filter(([, values]) => values.length));
/** Those that differ, and the names of those that are gone. @param secrets by name: an empty one was not typed, and what the server has stays @param isListing with commas, for the calls that take the names in one text */
export function optionsBetween(old: Options, next: Options, secrets: Record<string, string> = {}, isListing = false): Carried {
  const news: Carried = Object.fromEntries(Object.entries(next).filter(([name, values]) => JSON.stringify(values) !== JSON.stringify(old[name])).map(([name, values]) => [name, values.length === 1 ? values[0]! : values]));
  const gone = Object.keys(old).filter(name => !(name in next) && !(name in secrets)).sort();
  return { ...news, ...Object.fromEntries(Object.entries(secrets).filter(([, secret]) => secret)), ...(gone.length ? { delete: isListing ? gone.join(",") : gone } : {}) };
}
