/** Nothing for any value. Sorted. */
type Values = number[] | undefined;
/** When something comes round, as Proxmox writes it: `mon..fri 02:30`, `*-*-1 03:00`, `daily`. It is a part of what systemd understands, told in the time of the server unless it ends with `UTC`. @property weekdays from 1 for Monday. None for every day */
export type CalendarEvent = { weekdays: number[]; years: Values; months: Values; days: Values; hours: Values; minutes: Values; seconds: Values; isUniversal: boolean };

const shorthands: Record<string, string> = { minutely: "*:*", hourly: "*:00", daily: "00:00", weekly: "mon", monthly: "*-*-1", quarterly: "*-1,4,7,10-1", semiannually: "*-1,7-1", "semi-annually": "*-1,7-1", yearly: "*-1-1", annually: "*-1-1" };
const spelled = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"], whole = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"];
/** Thrown inside, for what Proxmox would not understand. */
class Misspelled extends Error {}
const sorted = (found: Iterable<number>) => [...new Set(found)].sort((a, b) => a - b);

/** `*`, `*` by steps, `1,15`, `8..18/2`, `5/2` */
function valuesIn(text: string, first: number, limit: number): Values {
  const number = (digits: string | undefined) => { const value = Number(digits); if (!digits || !/^\d+$/.test(digits) || value >= limit) throw new Misspelled(text); return value; }, from = (start: number, end: number, step: number) => { const found = []; for (let value = start; value <= end; value += step) found.push(value); return found; };
  if (text === "*") return undefined;
  if (text.startsWith("*/")) { const step = number(text.slice(2)); if (!step) throw new Misspelled(text); return from(first, limit - 1, step); }
  return sorted(text.split(",").flatMap(part => {
    const [span = "", step, ...more] = part.split("/"), [start, end, ...rest] = span.split(".."), low = number(start), high = end === undefined ? undefined : number(end), by = step === undefined ? undefined : number(step);
    if (more.length || rest.length || (high !== undefined && high < low)) throw new Misspelled(text);
    return by === 0 ? [low] : from(low, high ?? (by ? limit - 1 : low), by ?? 1);
  }));
}
/** `mon..wed,sat`, `fri..mon`. Whole names and capitals are understood too. */
const weekdaysIn = (text: string): number[] => sorted(text.toLowerCase().split(",").flatMap(part => {
  const [first = -1, last = first, ...rest] = part.split("..").map(name => Math.max(spelled.indexOf(name), whole.indexOf(name)));
  if (first < 0 || last < 0 || rest.length) throw new Misspelled(text);
  return Array.from({ length: ((last - first + 7) % 7) + 1 }, (_, index) => ((first + index) % 7) + 1);
}));

/** @returns nothing when Proxmox would not understand it */
export function readCalendar(text: string): CalendarEvent | undefined {
  const isUniversal = text.endsWith("UTC"), told = isUniversal ? text.slice(0, -3).trimEnd() : text, parts = (Object.hasOwn(shorthands, told) ? shorthands[told]! : told).match(/^(?:([a-z][a-z.,]*)[ \t]*)?(?:([\d*/.,]+(?:-[\d*/.,]+){1,2})[ \t]*)?([\d*/.,:]+)?$/i);
  const [, week, date, time] = parts ?? [];
  if (!week && !date && !time) return undefined;
  try {
    // `12-31` for every year, `15` for minutes alone.
    const [day, month, year = "*"] = date?.split("-").reverse() ?? ["*", "*"], clock = time?.split(":") ?? ["0", "0"], [hours = "*", minutes = "*", seconds = "0", ...more] = clock.length === 1 ? ["*", clock[0]!] : clock;
    if (more.length) return undefined;
    return { weekdays: week ? weekdaysIn(week) : [], years: valuesIn(year, 0, 2200), months: valuesIn(month!, 1, 13), days: valuesIn(day!, 1, 32), hours: valuesIn(hours, 0, 24), minutes: valuesIn(minutes, 0, 60), seconds: valuesIn(seconds, 0, 60), isUniversal };
  } catch (error) {
    if (error instanceof Misspelled) return undefined;
    throw error;
  }
}

const firstFrom = (values: Values, value: number, limit: number) => (values ? values.find(one => one >= value && one < limit) : value < limit ? value : undefined);
/** The first time it comes round after a moment, both in seconds. Nothing for one that never does, like 30 February. */
export function nextAfter(event: CalendarEvent, moment: number): number | undefined {
  const { isUniversal: isUTC, weekdays, years, months, days, hours, minutes, seconds } = event, at = (...parts: [number, number, number, number?, number?, number?]) => (isUTC ? Date.UTC(...parts) : new Date(...parts).getTime()) / 1000;
  const start = new Date((Math.floor(moment) + 1) * 1000);
  let [year, month, day] = isUTC ? [start.getUTCFullYear(), start.getUTCMonth(), start.getUTCDate()] : [start.getFullYear(), start.getMonth(), start.getDate()], clock = isUTC ? [start.getUTCHours(), start.getUTCMinutes(), start.getUTCSeconds()] : [start.getHours(), start.getMinutes(), start.getSeconds()];
  // As far as Proxmox looks.
  for (let tries = 0; tries < 1000; tries += 1) {
    const weekday = (new Date(Date.UTC(year, month, day)).getUTCDay() + 6) % 7 + 1, nextYear = firstFrom(years, year, 2200);
    if (nextYear === undefined) return undefined;
    if (nextYear !== year) [year, month, day] = [nextYear, 0, 1];
    else if (months && !months.includes(month + 1)) [month, day] = [month + 1, 1];
    else {
      if ((!days || days.includes(day)) && (!weekdays.length || weekdays.includes(weekday))) {
        for (let [hour = 0, minute = 0, second = 0] = clock, found = firstFrom(hours, hour, 24); found !== undefined; found = firstFrom(hours, found + 1, 24)) {
          if (found !== hour) [hour, minute, second] = [found, 0, 0];
          for (let one = firstFrom(minutes, minute, 60); one !== undefined; one = firstFrom(minutes, one + 1, 60)) {
            const last = firstFrom(seconds, one === minute ? second : 0, 60), next: number | undefined = last === undefined ? undefined : at(year, month, day, found, one, last);
            // An hour that the change of time leaves out does not come round that day.
            if (next !== undefined && next > moment && (isUTC || new Date(next * 1000).getHours() === found)) return next;
          }
        }
      }
      day += 1;
    }
    // Into the next month, or the next year.
    const real = new Date(Date.UTC(year, month, day));
    [year, month, day, clock] = [real.getUTCFullYear(), real.getUTCMonth(), real.getUTCDate(), [0, 0, 0]];
  }
  return undefined;
}
/** The times it comes round between two moments, `limit` of them at most. */
export function datesBetween(event: CalendarEvent, start: number, end: number, limit: number): number[] {
  const dates: number[] = [];
  for (let next: number | undefined = nextAfter(event, start); next !== undefined && next <= end && dates.length < limit; next = nextAfter(event, next)) dates.push(next);
  return dates;
}

/**
 * When a job comes round, the way people say it: some days of the week or of the month, at one time of the day. Proxmox can be told more intricate things. They have no rhythm.
 * @property days one at least, from 1. A month that has no such day goes by @property time in minutes
 */
export type Rhythm = { is: "week" | "month"; days: number[]; time: number };
/** Nothing for what cannot be said that way, and for what Proxmox would not understand. */
export function rhythmOf(schedule: string): Rhythm | undefined {
  const event = readCalendar(schedule), { hours, minutes, seconds, weekdays = [], days } = event ?? {};
  if (!event || event.isUniversal || event.years || event.months || seconds?.join() !== "0" || hours?.length !== 1 || minutes?.length !== 1) return undefined;
  const time = hours[0]! * 60 + minutes[0]!;
  if (!days) return { is: "week", days: weekdays.length ? weekdays : [1, 2, 3, 4, 5, 6, 7], time };
  // The 13th when it is a Friday: not something one picks on a calendar.
  return weekdays.length ? undefined : { is: "month", days, time };
}
/** `02:30` */
export const clockOf = (time: number): string => `${String(Math.floor(time / 60)).padStart(2, "0")}:${String(time % 60).padStart(2, "0")}`;
/** `2:30`, `02h30`, `0230` */
export function readClock(text: string): number | undefined {
  const [, hours, minutes = "0"] = text.match(/^\s*(\d{1,2})\s*[:h]?\s*(\d{2})?\s*$/i) ?? [];
  return hours !== undefined && Number(hours) < 24 && Number(minutes) < 60 ? Number(hours) * 60 + Number(minutes) : undefined;
}
/** As Proxmox writes it: `mon..fri 02:30`. Three in a row or more are written as a range. */
export function scheduleOf({ is, days, time }: Rhythm): string {
  const name = (day: number) => (is === "week" ? spelled[day - 1]! : String(day)), runs: number[][] = [];
  if (is === "week" && days.length === 7) return clockOf(time);
  for (const day of sorted(days)) runs.at(-1)?.at(-1) === day - 1 ? runs.at(-1)!.push(day) : runs.push([day]);
  return `${is === "month" ? "*-*-" : ""}${runs.map(run => (run.length > 2 ? `${name(run[0]!)}..${name(run.at(-1)!)}` : run.map(name).join(","))).join(",")} ${clockOf(time)}`;
}
/** Adds a day, or takes it away unless it is the last one. */
export const withDay = (rhythm: Rhythm, day: number): Rhythm => ({ ...rhythm, days: !rhythm.days.includes(day) ? sorted([...rhythm.days, day]) : rhythm.days.length > 1 ? rhythm.days.filter(other => other !== day) : rhythm.days });
