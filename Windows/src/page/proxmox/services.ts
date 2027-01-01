import * as v from "valibot";
import type { Link } from "../servers/link.ts";
import { taskIn } from "./calls.ts";
import { text } from "./loose.ts";

/** `finished`: it had one thing to do, and has done it. `changing`: on its way to another state. */
export type ServiceState = "running" | "finished" | "stopped" | "failed" | "changing";
/** A program that runs in the background of a host. @property id `pveproxy` @property summary what systemd says of it, in English @property startsWithHost nothing for one that others start when they need it */
export type Service = { id: string; summary: string; state: ServiceState; startsWithHost: boolean | undefined };
export const isRunning = ({ state }: Service): boolean => state === "running" || state === "finished";
/** Without these there is no Proxmox left to ask anything of. It refuses to stop them. */
export const isEssential = ({ id }: Service): boolean => ["pveproxy", "pvedaemon", "pve-cluster"].includes(id);
/** `reload`: it starts anew without letting go of whoever it is talking to. One that cannot is restarted. */
export type ServiceOrder = "start" | "stop" | "restart" | "reload";

const Entries = v.array(v.object({ service: text, desc: v.nullish(text, ""), state: text, "active-state": v.nullish(text), "unit-state": v.nullish(text) }));
function stateIn(active: string, detail: string): ServiceState {
  if (active === "active" || active === "running") return detail === "exited" ? "finished" : "running";
  if (["activating", "deactivating", "reloading", "refreshing"].includes(active)) return "changing";
  return active === "failed" || detail === "failed" ? "failed" : "stopped";
}
const starts = (unit: string | null | undefined) => (["enabled", "enabled-runtime", "alias", "linked", "linked-runtime", "generated"].includes(unit ?? "") ? true : ["disabled", "masked", "masked-runtime"].includes(unit ?? "") ? false : undefined);
/** Those Proxmox looks after, as far as they are installed. Servers older than version 7.2 only have the detail of their state. */
export const readingServices = (link: Link, node: string): Promise<Service[]> => link.get(["nodes", node, "services"], answer => v.parse(Entries, answer).filter(entry => entry["unit-state"] !== "not-found").map(({ service, desc, state, "active-state": active, "unit-state": unit }) => ({ id: service, summary: desc, state: stateIn(active ?? state, state), startsWithHost: starts(unit) })));
/** @returns the task */
export const giveService = async (link: Link, node: string, service: string, order: ServiceOrder): Promise<string> => taskIn(await link.send("POST", ["nodes", node, "services", service, order]));
