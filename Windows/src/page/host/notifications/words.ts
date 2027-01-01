import { Bell, Cable, CircleArrowDown, DatabaseBackup, type LucideIcon, Mail, RefreshCw } from "lucide-react";
import { clockOf } from "../../proxmox/calendar.ts";
import { type Condition, type Event, type Hours, type Plan, readHours, type Rule, severities, type Severity } from "../../proxmox/notifications.ts";
import { rhythmWords } from "../backups/words.ts";
import { titleOf } from "./channels.ts";

const list = (type: "conjunction" | "disjunction") => { const format = new Intl.ListFormat("fr-FR", { type }); return (words: string[]) => format.format(words); }, and = list("conjunction"), or = list("disjunction");
export const capital = (text: string): string => text.charAt(0).toUpperCase() + text.slice(1);

/** A kind of event, as the field `type` tells it: those of Proxmox, the most useful first. */
export const knownKinds: Record<string, { plural: string; icon: LucideIcon }> = {
  vzdump: { plural: "sauvegardes", icon: DatabaseBackup }, "package-updates": { plural: "mises à jour", icon: CircleArrowDown }, "system-mail": { plural: "mails du système", icon: Mail }, replication: { plural: "réplications", icon: RefreshCw }, fencing: { plural: "serveurs isolés", icon: Cable },
};
export const pluralOf = (kind: string): string => knownKinds[kind]?.plural ?? `«\u00A0${kind}\u00A0»`;
export const iconFor = (kinds: string[]): LucideIcon => (kinds.length === 1 ? knownKinds[kinds[0]!]?.icon : undefined) ?? Bell;
export const severityWords: Record<Severity, string> = { info: "Information", notice: "À savoir", warning: "Attention", error: "Échec", unknown: "Non précisée" };
export const eventWords: Record<Event, string> = { failedBackup: "les sauvegardes ratées", doneBackup: "les sauvegardes réussies", failedReplication: "les réplications ratées", lostHost: "les serveurs isolés", updates: "les mises à jour disponibles", systemMail: "les mails du système" };
export const saidTogether = and;

const named = (chosen: Severity[]) => or(severities.filter(severity => chosen.includes(severity)).map(severity => severityWords[severity].toLowerCase()));
/** `qui échouent` after what they are about, `ce qui échoue` alone. */
function severityPhrase(chosen: Severity[], isPlural: boolean): string {
  const own = severities.filter(severity => chosen.includes(severity)).join();
  if (own === "error") return isPlural ? "qui échouent" : "ce qui échoue";
  if (own === "warning,error") return isPlural ? "qui posent problème" : "ce qui pose problème";
  if (own === "info" || own === "info,notice") return isPlural ? "qui se passent bien" : "ce qui se passe bien";
  return isPlural ? `de gravité ${named(chosen)}` : `ce qui est de gravité ${named(chosen)}`;
}
/** `du lundi au vendredi de 08:00 à 18:00` */
const hoursWords = ({ days, start, end }: Hours) => `${rhythmWords({ is: "week", days, time: start }).toLowerCase().replace(" à ", " de ")} à ${clockOf(end)}`;
/** Those of the scheduled backups say little: `backup-5e1f0c2a-77b1` */
export const jobName = ({ values }: Plan, id: string): string => values.find(({ field, value }) => field === "job-id" && value === id)?.comment || id;

/** What meets all of the conditions: `les sauvegardes qui échouent sur aris` */
function phraseOf(plan: Plan, conditions: Condition[]): { text: string; isPlural: boolean; standsAlone: boolean } {
  const rest = [...conditions], take = <Kind extends Condition>(isIt: (condition: Condition) => condition is Kind): Kind | undefined => { const at = rest.findIndex(isIt); return at < 0 ? undefined : (rest.splice(at, 1)[0] as Kind); };
  const kinds = take((one): one is Extract<Condition, { is: "among" }> => one.is === "among" && one.field === "type"), severity = take((one): one is Extract<Condition, { is: "severity" }> => one.is === "severity");
  const words = [kinds && and(kinds.values.map(kind => `les ${pluralOf(kind)}`)), severity && severityPhrase(severity.severities, !!kinds), ...rest.map(condition => {
    switch (condition.is) {
      case "severity": return `de gravité ${named(condition.severities)}`;
      case "among": return condition.field === "hostname" ? `sur ${or(condition.values)}` : condition.field === "job-id" ? `de ${or(condition.values.map(job => `«\u00A0${jobName(plan, job)}\u00A0»`))}` : `dont ${condition.field} est ${or(condition.values)}`;
      case "pattern": return `dont ${condition.field} correspond à ${condition.pattern}`;
      case "hours": { const hours = readHours(condition.text); return hours ? hoursWords(hours) : `à ${condition.text}`; }
      case "expression": return "";
    }
  })];
  return { text: words.filter(Boolean).join(" "), isPlural: !!kinds, standsAlone: !!kinds || !!severity };
}
function subjectOf(plan: Plan, { conditions, isAnyEnough, isInverted }: Rule): { text: string; isPlural: boolean } {
  if (!conditions.length) return { text: "tout", isPlural: false };
  if (conditions.some(({ is }) => is === "expression")) return { text: "ce que choisit son expression", isPlural: false };
  // One is enough: each is said for itself.
  const parts = isAnyEnough ? conditions.map(condition => phraseOf(plan, [condition])) : [phraseOf(plan, conditions)], text = parts.map(({ text }) => text).join(", ou ");
  if (isInverted) return { text: `tout sauf ${text}`, isPlural: false };
  return { text: !text ? "tout" : parts.every(({ standsAlone }) => standsAlone) ? text : `tout ${text}`, isPlural: parts.length > 1 || parts[0]!.isPlural };
}
/** « Les sauvegardes qui échouent vont à Téléphone » */
export function sentenceFor(plan: Plan, rule: Rule): string {
  const { text, isPlural } = subjectOf(plan, rule), verb = isPlural ? "vont" : "va", names = and(rule.targets.map(id => { const target = plan.targets.find(target => target.id === id); return target ? titleOf(target) : id; }));
  return capital(`${text} ${names ? `${verb} à ${names}` : `ne ${verb} nulle part`}`);
}
