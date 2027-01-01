import { amount, time } from "../../design/format.ts";
import type { BackupJob } from "../../proxmox/backupJobs.ts";
import { datesBetween, readCalendar, type Rhythm, rhythmOf, clockOf } from "../../proxmox/calendar.ts";
import { free, loadOf, type Machine, type Storage } from "../../proxmox/cluster.ts";
import { courseOf, keepsAll, type KeptSpan, type Retention, spans } from "../../proxmox/retention.ts";
import { counted } from "../../words/french.ts";

export const weekdayNames = ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"];
const weekWords = (days: number[]): string => {
  const first = days[0]!, last = days.at(-1)!, name = (day: number) => weekdayNames[day - 1]!;
  if (days.length === 7) return "Chaque jour";
  if (days.join() === "6,7") return "Le week-end";
  // Those that follow each other are said from one end to the other.
  return days.length > 2 && last - first === days.length - 1 ? `Du ${name(first)} au ${name(last)}` : `Chaque ${days.map(name).join(", ")}`;
};
/** « Chaque jour à 02:30 », « Du lundi au vendredi à 02:30 », « Le 1er du mois à 02:30 » */
export const rhythmWords = ({ is, days, time }: Rhythm): string => `${is === "week" ? weekWords(days) : `${days.length === 1 ? "Le" : "Les"} ${days.map(day => (day === 1 ? "1er" : day)).join(", ")} du mois`} à ${clockOf(time)}`;
/** What Proxmox was told when no words say it. */
export const whenWords = (schedule: string): string => { const rhythm = rhythmOf(schedule); return rhythm ? rhythmWords(rhythm) : schedule; };
const dayOf = new Intl.DateTimeFormat("fr-FR", { weekday: "short", day: "numeric", month: "short" });
/** « jeu. 31 déc. à 02:30 » */
export const dayAndTime = (seconds: number): string => `${dayOf.format(seconds * 1000)} à ${time(seconds)}`;

const units: Record<KeptSpan, [one: string, several: string]> = { last: ["dernière", "dernières"], hourly: ["heure", "heures"], daily: ["jour", "jours"], weekly: ["semaine", "semaines"], monthly: ["mois", "mois"], yearly: ["an", "ans"] };
/** « 7 jours, 4 semaines, 3 mois » */
export const retentionWords = (retention: Retention): string => (keepsAll(retention) ? "Toutes gardées" : spans.flatMap(span => { const count = retention[span]; return !count ? [] : span === "last" && count === 1 ? ["la dernière"] : [`${count}\u00A0${units[span][count > 1 ? 1 : 0]}`]; }).join(", "));

/** « Toutes les machines », « Toutes sauf web », « web, home-lab » */
export function subjectsOf({ machines: chosen }: BackupJob, machines: Machine[]): string {
  const names = (ids: number[]) => ids.map(id => machines.find(machine => machine.id === id)?.name ?? String(id)).join(", ");
  return chosen.is === "pool" ? `Pool ${chosen.name}` : chosen.is === "only" ? names(chosen.machines) : chosen.except.length ? `Toutes sauf ${names(chosen.except)}` : "Toutes les machines";
}

/** How much room the backups of some machines take, as far as anybody can tell before they are made. @property each bytes for one backup of each machine, at the very least @property free what the storage has left */
export type Weight = { each: number; free: number };
/** A backup weighs about what the last one did, or half of what a container holds. A virtual machine that was never backed up says nothing. @param latest the size of the last backup of each machine */
export const weightOf = (machines: Machine[], latest: Map<number, { size: number }>, storage: Storage | undefined): Weight => ({ each: machines.reduce((sum, machine) => sum + (latest.get(machine.id)?.size ?? (loadOf(machine)?.disk ?? 0) / 2), 0), free: storage?.usage ? free(storage.usage) : 0 });
const choices: { retention: Retention; count: number }[] = [{ retention: { daily: 7, weekly: 4, monthly: 6 }, count: 17 }, { retention: { daily: 7, weekly: 4 }, count: 11 }, { retention: { daily: 4, weekly: 2 }, count: 6 }, { retention: { last: 3 }, count: 3 }, { retention: { last: 2 }, count: 2 }];
/** The most generous of the usual choices that has a chance to fit, with a fifth of the room left alone. */
export const proposalFor = ({ each, free }: Weight): Retention => choices.find(({ count }) => each * count <= free * 0.8)?.retention ?? { last: 1 };

/** What is left of a schedule after a year: how many for each machine, and how old the oldest is. */
export function outlookOf(retention: Retention, schedule: string, weight: Weight, now = Date.now() / 1000): { text: string; isTight: boolean } | undefined {
  const event = readCalendar(schedule), end = new Date(now * 1000);
  if (!event || keepsAll(retention)) return undefined;
  end.setFullYear(end.getFullYear() + 1);
  const { kept } = courseOf(retention, [], datesBetween(event, now, end.getTime() / 1000, 9000)), total = weight.each * kept.length, oldest = kept.at(-1);
  if (oldest === undefined) return undefined;
  if (total > weight.free) return { text: `Il faudrait au moins ${amount(total)}, et il y a ${amount(weight.free)} libres`, isTight: true };
  const days = Math.max(1, Math.floor((end.getTime() / 1000 - oldest) / 86_400));
  return { text: `Au bout d’un an\u00A0: ${kept.length} par machine, la plus ancienne de ${days < 60 ? counted(days, "jour") : `${Math.floor(days / 30)} mois`}`, isTight: false };
}
