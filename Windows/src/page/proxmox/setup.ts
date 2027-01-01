import * as v from "valibot";
import { Configuration } from "./configuration/configuration.ts";
import { number, text } from "./loose.ts";

/** How a machine is set up, and what waits for its next start. */
export type Setup = {
  /** What it runs with. */
  current: Configuration;
  /** What it will run with once it has restarted. */
  next: Configuration;
  /** Goes back with a change: Proxmox then refuses it if somebody else has changed something in between. */
  digest: string;
};

/** An empty text is not nothing: a machine whose `boot` is empty starts from no disk. Proxmox then answers with a space. */
const value = v.nullish(v.pipe(text, v.transform(written => (written.trim() ? written : ""))));
const Entries = v.array(v.object({ key: v.string(), value, pending: value, delete: v.nullish(number, 0) }));

/** Reads `/pending`. */
export function readSetup(entries: unknown): Setup {
  const current: Record<string, string> = {}, next: Record<string, string> = {};
  let digest = "";
  for (const entry of v.parse(Entries, entries)) {
    if (entry.key === "digest") {
      digest = entry.value ?? "";
      continue;
    }
    // A setting that is only waiting has no value yet.
    if (entry.value != null) current[entry.key] = entry.value;
    const later = entry.delete > 0 ? undefined : (entry.pending ?? entry.value);
    if (later != null) next[entry.key] = later;
  }
  return { current: new Configuration(current), next: new Configuration(next), digest };
}
