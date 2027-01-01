import { month as monthName } from "../../design/format.ts";

/** The last days in a row, today at the end. */
export type Days = {
  /** Those that have a backup, by their place in the row. */
  kept: ReadonlySet<number>;
  /** Where each month starts, without one so close to today that its name would not fit. */
  months: { day: number; title: string }[];
};

/** @param backups when each was made, in seconds */
export function daysOf(count: number, backups: number[], today = new Date()): Days {
  const start = (date: Date) => new Date(date.getFullYear(), date.getMonth(), date.getDate()), last = start(today);
  const placeOf = (date: Date): number | undefined => {
    // Rounded: two days of the year do not last 24 hours.
    const place = count - 1 - Math.round((last.getTime() - start(date).getTime()) / 86_400_000);
    return place >= 0 && place < count ? place : undefined;
  };
  const months: Days["months"] = [];
  for (let first = new Date(last.getFullYear(), last.getMonth(), 1); ; first = new Date(first.getFullYear(), first.getMonth() - 1, 1)) {
    const day = placeOf(first);
    if (day === undefined) break;
    if (count - day > 13) months.unshift({ day, title: monthName(first.getTime() / 1000) });
  }
  return { kept: new Set(backups.flatMap(seconds => placeOf(new Date(seconds * 1000)) ?? [])), months };
}
