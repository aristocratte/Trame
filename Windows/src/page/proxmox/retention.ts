import { Fields } from "./configuration/fields.ts";

/** In the order Proxmox goes through them: each one only looks at what those before it have left. `last`: whenever they were made. The others: the latest one of each hour, day, ISO week, month or year that has some. */
export const spans = ["last", "hourly", "daily", "weekly", "monthly", "yearly"] as const;
export type KeptSpan = (typeof spans)[number];
/** How many backups of a machine are kept on a storage: `keep-last=3,keep-daily=7`. The others are deleted each time a new one has been made. Without any number, Proxmox deletes nothing. */
export type Retention = Partial<Record<KeptSpan, number>>;

export const keepsAll = (retention: Retention): boolean => spans.every(span => !retention[span]);
export function readRetention(text: string | undefined): Retention {
  const fields = Fields.read(text);
  return Object.fromEntries(spans.flatMap(span => { const count = Number(fields.get(`keep-${span}`) ?? 0); return count > 0 ? [[span, count]] : []; }));
}
export const writeRetention = (retention: Retention): string => (keepsAll(retention) ? "keep-all=1" : spans.filter(span => retention[span]).map(span => `keep-${span}=${retention[span]}`).join(","));

/** What tells an hour, a day, a week from another. */
function stampsOf(seconds: number): Record<KeptSpan, number> {
  const date = new Date(seconds * 1000), month = date.getFullYear() * 12 + date.getMonth(), day = month * 32 + date.getDate();
  // The week of its Thursday, which says what year it belongs to.
  const thursday = new Date(date.getFullYear(), date.getMonth(), date.getDate() - ((date.getDay() + 6) % 7) + 3), weeks = Math.floor((thursday.getTime() - new Date(thursday.getFullYear(), 0, 1).getTime()) / 604_800_000);
  return { last: seconds, hourly: day * 24 + date.getHours(), daily: day, weekly: thursday.getFullYear() * 54 + weeks, monthly: month, yearly: date.getFullYear() };
}

/** Whether each one stays, the newest first. This is what Proxmox does, step by step. */
function marksOf(dates: number[], retention: Retention): boolean[] {
  const stamps = dates.map(stampsOf), marks: (boolean | undefined)[] = dates.map(() => undefined);
  for (const span of spans) {
    const most = retention[span] ?? 0, covered = new Set(stamps.filter((_, index) => marks[index]).map(stamp => stamp[span])), found = new Set<number>();
    if (!most) continue;
    for (const [index, stamp] of stamps.entries()) {
      if (marks[index] !== undefined || covered.has(stamp[span])) continue;
      if (found.has(stamp[span])) marks[index] = false;
      else {
        if (found.size >= most) break;
        found.add(stamp[span]);
        marks[index] = true;
      }
    }
  }
  return marks.map(mark => mark ?? false);
}

/**
 * What becomes of the backups of a machine, made one after the other. In seconds.
 * @param existing those that are there already, without the protected ones, which Proxmox neither counts nor deletes @param runs when the others are made, oldest first
 * @returns those that stay, newest first, and those that are gone, with the date of the backup that took their place
 */
export function courseOf(retention: Retention, existing: number[], runs: number[]): { kept: number[]; deleted: Map<number, number> } {
  const deleted = new Map<number, number>(), newestFirst = (dates: number[]) => dates.toSorted((a, b) => b - a);
  if (keepsAll(retention)) return { kept: newestFirst([...existing, ...runs]), deleted };
  let dates = newestFirst(existing);
  for (const run of runs) {
    dates = [run, ...dates];
    const marks = marksOf(dates, retention);
    for (const [index, date] of dates.entries()) if (!marks[index]) deleted.set(date, run);
    dates = dates.filter((_, index) => marks[index]);
  }
  return { kept: dates, deleted };
}
