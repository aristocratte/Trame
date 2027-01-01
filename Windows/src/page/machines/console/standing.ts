import type { Ending, Stage } from "../../consoles/call.ts";
import { type Command, mainCommands, refusalOf, type Situation } from "../commands.ts";
import type { Job } from "../jobs.ts";
import type { Reading } from "../file.ts";
import type { Gap, Way } from "./offer.ts";

/**
 * How far one is from the console of a machine.
 *
 * `connecting`: being called, or about to be. `template`: it never starts. `unknown`: its host does not answer. `resting`: off, asleep or paused, and what gets it going. `busy`: something is being done to it that has to end first. `reading`: what it runs with is being read. `closed`: the machine has no such console, for now.
 */
export type Standing =
  | { is: "live" | "connecting" | "template" | "unknown" | "busy" | "reading" }
  | { is: "ended"; ending: Ending }
  | { is: "resting"; command: Command }
  | { is: "unreadable"; reason: string }
  | { is: "closed"; kind: Way["kind"]; gap: Gap };

/** The machine is off at some point before the end of it. */
const turnsOff = (job: Job): boolean => job.is === "shutDown" || (job.is === "power" && ["shutdown", "stop", "reboot", "hibernate"].includes(job.action));
/** The machine goes away and comes back: a console that ends meanwhile is only waiting for it. */
const breaksConsoles = (job: Job): boolean => turnsOff(job) || job.is === "restoreSnapshot" || job.is === "migrate" || (job.is === "power" && job.action === "start");
/** The machine is on at the end of it, whatever a list that is a few seconds late still says. */
export const turnsOn = (job: Job): boolean => job.is === "power" && ["start", "resume", "reboot"].includes(job.action);

/** @param stage of the last call, nothing when there was none */
export function standingOf(situation: Situation, way: Reading<Way>, stage: Stage | undefined): Standing {
  const { machine: { state }, job } = situation, isPaused = state.is === "paused", isOff = state.is === "stopped";
  // A line that answers knows better than the list of machines, which is a few seconds late.
  if ((stage === "live" || stage === "connecting") && !isPaused) return { is: stage };
  if (state.is === "template" || state.is === "unknown") return { is: state.is };
  if (!way) return { is: "reading" };
  if ("failure" in way) return { is: "unreadable", reason: way.failure };
  const { kind, gap } = way.value;
  // The start it waits for may be on its way.
  if (gap && !(isOff && gap.is === "atNextStart")) return gap.is === "atNextStart" && job && turnsOff(job) ? { is: "busy" } : { is: "closed", kind, gap };
  if (isOff || isPaused) {
    const command = mainCommands(situation).find(command => command === "start" || command === "resume");
    return command && !refusalOf(command, situation) ? { is: "resting", command } : { is: "busy" };
  }
  if (stage && typeof stage === "object") return job && breaksConsoles(job) ? { is: "busy" } : { is: "ended", ending: stage };
  return { is: "connecting" };
}
