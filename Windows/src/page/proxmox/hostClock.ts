import * as v from "valibot";
import type { Link } from "../servers/link.ts";
import { number, text } from "./loose.ts";

/** The time as a host has it. @property zone `Europe/Paris` @property lead how far it is ahead of this computer, in seconds. Behind when negative. Good to a second or so */
export type HostClock = { zone: string; lead: number };
/** Codes of six digits are refused past half a minute, and certificates seem to be from another day. */
export const isOff = ({ lead }: HostClock): boolean => Math.abs(lead) > 15;
export async function readingClock(link: Link, node: string): Promise<HostClock> {
  const asked = Date.now(), { time, timezone } = await link.get(["nodes", node, "time"], answer => v.parse(v.object({ time: number, timezone: text }), answer));
  // It was read halfway between the question and the answer, and has lost its fraction of a second.
  return { zone: timezone, lead: time + 0.5 - (asked + Date.now()) / 2000 };
}
export const setZone = async (link: Link, node: string, zone: string): Promise<void> => void (await link.send("PUT", ["nodes", node, "time"], { timezone: zone }));
