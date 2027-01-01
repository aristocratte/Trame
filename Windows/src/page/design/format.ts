// Proxmox counts in powers of 1024, and so do people when they say that a machine has 4 Go of memory.

const units = ["o", "Ko", "Mo", "Go", "To"];
const space = "\u00A0";
const plain = new Intl.NumberFormat("fr-FR", { maximumFractionDigits: 1 });
const whole = new Intl.NumberFormat("fr-FR", { maximumFractionDigits: 0 });
const hundredths = new Intl.NumberFormat("fr-FR", { minimumFractionDigits: 2, maximumFractionDigits: 2 });

export const number = (value: number): string => (value < 100 ? plain : whole).format(value);
export const twoDigits = (value: number): string => hundredths.format(value);

/** The power of 1024 an amount is said in. */
function rank(bytes: number): number {
  let value = bytes, unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit += 1;
  }
  return unit;
}

export const amount = (bytes: number): string => `${number(bytes / 1024 ** rank(bytes))}${space}${units[rank(bytes)]}`;
/** `8,3 / 10 Go`, with both figures in the unit of the total. */
export const amountOf = (used: number, total: number): string => `${number(used / 1024 ** rank(total))} / ${amount(total)}`;
export const perSecond = (bytes: number): string => `${amount(Math.round(bytes))}/s`;
/** One decimal under 10 %, where a homelab spends its days. */
export const percent = (share: number): string => `${number(share < 0.1 ? Math.round(share * 1000) / 10 : Math.round(share * 100))}${space}%`;

/** `30 j`, `3 h`, `12 min`, `4 s`. */
export function coarse(seconds: number): string {
  if (seconds < 60) return `${Math.floor(seconds)}${space}s`;
  if (seconds < 3600) return `${Math.floor(seconds / 60)}${space}min`;
  return seconds < 86_400 ? `${Math.floor(seconds / 3600)}${space}h` : `${Math.floor(seconds / 86_400)}${space}j`;
}

const withDate = (options: Intl.DateTimeFormatOptions) => {
  const format = new Intl.DateTimeFormat("fr-FR", options);
  return (seconds: number) => format.format(seconds * 1000);
};
/** `16:41` */
export const time = withDate({ hour: "2-digit", minute: "2-digit" });
/** `lun. 22` */
export const weekday = withDate({ weekday: "short", day: "numeric" });
/** `22 déc.` */
export const day = withDate({ day: "numeric", month: "short" });
/** `déc.` */
export const month = withDate({ month: "short" });
/** `27 oct. 2026, 02:41` */
export const precise = (seconds: number): string => `${fullDay(seconds)}, ${time(seconds)}`;
/** `16:41` today, `23 déc.` before. */
export const brief = (seconds: number): string => (new Date(seconds * 1000).toDateString() === new Date().toDateString() ? time : day)(seconds);
/** `il y a 3 j` */
export const ago = (seconds: number): string => `il y a ${coarse(Math.max(0, Date.now() / 1000 - seconds))}`;
/** `22 déc. 2026` */
export const fullDay = withDate({ day: "numeric", month: "short", year: "numeric" });
/** `Décembre`, `Décembre 2025` once the year is over. */
export const fullMonth = (seconds: number): string => {
  const isOver = new Date(seconds * 1000).getFullYear() !== new Date().getFullYear(), name = (isOver ? monthAndYear : wholeMonth)(seconds);
  return name.charAt(0).toUpperCase() + name.slice(1);
};
const wholeMonth = withDate({ month: "long" }), monthAndYear = withDate({ month: "long", year: "numeric" });
