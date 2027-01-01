import * as v from "valibot";
import type { Link } from "../servers/link.ts";
import { text } from "./loose.ts";

/** What is wanted of the journal of a host, in seconds. @property service one of those of `readingServices`, nothing for all that is written @property zone of the host: it is asked for hours as it reads them on its own clock */
export type JournalQuery = { service: string | undefined; since?: number | undefined; until?: number | undefined; zone: string };
/** @property day `Dec 27` @property time `16:41:02`, on the clock of the host @property message may have several lines */
export type JournalLine = { day: string; time: string; program: string; message: string };
/** Where a journal goes on: the place of its last line, as systemd knows it, or how many lines of what was asked for have been read. */
export type Mark = { cursor: string } | { count: number };
/** Between the last line before the host went off and the first one after it came back. */
export const isRestart = ({ program, message }: JournalLine): boolean => !program && /^-- (Reboot|Boot )/.test(message);
/** `Dec 27 16:41:02 aris pvedaemon[1234]: <root@pam> successful auth`. What does not look like that is a message and nothing else. */
export function readJournalLine(line: string): JournalLine {
  const [, day, time, program, message] = line.match(/^([A-Z][a-z]{2} [ \d]\d) ([\d:]{8}) \S+ ([^[:\s][^[:]*)(?:\[\d+\])?: ?(.*)$/s) ?? [];
  return day !== undefined ? { day, time: time!, program: program!, message: message! } : { day: "", time: "", program: "", message: line };
}
/** `2027-01-01 16:41:02`, where the host is. */
export const hostTime = (seconds: number, zone: string): string => new Date(seconds * 1000).toLocaleString("sv-SE", { timeZone: zone });
const Lines = v.array(v.nullish(text, ""));
/** @param mark where to go on from. Without one nor a date, it starts with the last lines. For one service it starts at the very beginning: give it a date @returns the oldest line first, and where it goes on. Nothing when nothing has been read: the next page starts where this one did */
export async function readingJournal(link: Link, node: string, { service, since, until, zone }: JournalQuery, mark?: Mark): Promise<{ lines: JournalLine[]; end: Mark | undefined }> {
  if (service) {
    // Proxmox reads that one from its beginning, and counts the lines.
    const read = mark && "count" in mark ? mark.count : 0, when = (name: string, seconds: number | undefined): Record<string, string> => (seconds === undefined ? {} : { [name]: hostTime(seconds, zone) });
    const lines = await link.get(["nodes", node, "syslog"], answer => v.parse(v.array(v.object({ t: v.nullish(text, "") })), answer).map(({ t }) => t), { service, start: String(read), limit: "50000", ...when("since", since), ...when("until", until) });
    // What it says when there is nothing, itself or through systemd.
    const written = lines.filter(line => line !== "no content" && line !== "-- No entries --");
    return { lines: written.map(readJournalLine), end: { count: read + written.length } };
  }
  const from: Record<string, string> = mark && "cursor" in mark ? { startcursor: mark.cursor } : since === undefined ? {} : { since: String(Math.floor(since)) }, to: Record<string, string> = until === undefined ? {} : { until: String(Math.floor(until)) }, asked = { ...from, ...to };
  const all = await link.get(["nodes", node, "journal"], answer => v.parse(Lines, answer), Object.keys(asked).length ? asked : { lastentries: "500" });
  // The first and the last say where the page starts and ends. An empty page may have one of them, or none: `s=4f2e…;i=1a2b;b=…`
  const isCursor = (line: string) => /^s=[0-9a-f]+;i=[0-9a-f]+;[a-z0-9=;]+$/.test(line), cursor = all.findLast(isCursor);
  return { lines: all.filter(line => !isCursor(line)).map(readJournalLine), end: cursor ? { cursor } : mark };
}
