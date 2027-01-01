import type { Link } from "../servers/link.ts";
import { taskIn } from "./calls.ts";

const order = async (link: Link, node: string, command: "reboot" | "shutdown"): Promise<void> => void (await link.send("POST", ["nodes", node, "status"], { command }));
export const restartHost = (link: Link, node: string): Promise<void> => order(link, node, "reboot");
export const shutDownHost = (link: Link, node: string): Promise<void> => order(link, node, "shutdown");
/** By the network, from another host. */
export const wakeHost = async (link: Link, node: string): Promise<void> => void (await link.send("POST", ["nodes", node, "wakeonlan"]));
/** One after the other, in their order. Even those that do not start with the server. @returns the task */
export const startMachines = async (link: Link, node: string, machines: number[]): Promise<string> => taskIn(await link.send("POST", ["nodes", node, "startall"], { force: "1", vms: machines.join(",") }));
/** Those that do not answer within three minutes have their power cut. @returns the task */
export const shutDownMachines = async (link: Link, node: string, machines: number[]): Promise<string> => taskIn(await link.send("POST", ["nodes", node, "stopall"], { "force-stop": "1", vms: machines.join(",") }));
