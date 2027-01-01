import { day, fullDay, month, time, weekday } from "../design/format.ts";
import type { Span } from "../proxmox/history.ts";

/** How far back a chart looks. */
type Reach = {
  title: string;
  /** In seconds, as all that follows. */
  duration: number;
  /** Between two averages of version 8. Version 9 keeps more of them. */
  usualStep: number;
  /** Under the chart: `16:30`, `lun. 22`, `22 déc.` */
  label: (at: number) => string;
  /** As precise as the measures are. */
  moment: (at: number) => string;
  /** Round moments to write under it, from the first at or before the start. */
  first: (start: Date) => Date;
  next: (tick: Date) => Date;
};

const from = (date: Date, change: (copy: Date) => void): Date => {
  const copy = new Date(date);
  change(copy);
  return copy;
};
const midnight = (date: Date) => from(date, copy => copy.setHours(0, 0, 0, 0));

export const reaches: Record<Span, Reach> = {
  hour: {
    title: "1\u00A0h", duration: 3600, usualStep: 60, label: time, moment: time,
    first: start => from(start, copy => copy.setMinutes(0, 0, 0)), next: tick => from(tick, copy => copy.setMinutes(copy.getMinutes() + 10)),
  },
  day: {
    title: "24\u00A0h", duration: 86_400, usualStep: 1800, label: time, moment: at => `${weekday(at)}, ${time(at)}`,
    first: midnight, next: tick => from(tick, copy => copy.setHours(copy.getHours() + 4)),
  },
  week: {
    title: "7\u00A0j", duration: 7 * 86_400, usualStep: 10_800, label: weekday, moment: at => `${weekday(at)}, ${time(at)}`,
    first: midnight, next: tick => from(tick, copy => copy.setDate(copy.getDate() + 1)),
  },
  month: {
    title: "30\u00A0j", duration: 30 * 86_400, usualStep: 43_200, label: day, moment: at => `${day(at)}, ${time(at)}`,
    // On Mondays.
    first: start => from(midnight(start), copy => copy.setDate(copy.getDate() - ((copy.getDay() + 6) % 7))), next: tick => from(tick, copy => copy.setDate(copy.getDate() + 7)),
  },
  year: {
    title: "1\u00A0an", duration: 365 * 86_400, usualStep: 604_800, label: month, moment: fullDay,
    first: start => from(midnight(start), copy => copy.setMonth(copy.getMonth() - (copy.getMonth() % 2), 1)), next: tick => from(tick, copy => copy.setMonth(copy.getMonth() + 2)),
  },
};

export const spans: Span[] = ["hour", "day", "week", "month", "year"];

/** Far enough from the edges for their labels. */
export function ticks(span: Span, start: number, end: number): number[] {
  const { first, next } = reaches[span], margin = (end - start) * 0.04, found: number[] = [];
  for (let tick = first(new Date(start * 1000)); tick.getTime() / 1000 <= end - margin; tick = next(tick)) {
    const at = tick.getTime() / 1000;
    if (at >= start + margin) found.push(at);
  }
  return found;
}
