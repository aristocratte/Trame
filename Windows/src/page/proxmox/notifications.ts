import * as v from "valibot";
import type { Carried } from "../../bridge.ts";
import { attempt, type Link } from "../servers/link.ts";
import { clockOf, rhythmOf, scheduleOf } from "./calendar.ts";
import { text } from "./loose.ts";
import { type Options, optionsBetween, optionsFrom } from "./options.ts";
import { readWebhook, type Webhook, webhookOptions } from "./webhook.ts";

/** What Proxmox calls the ways it knows. Before version 8.3, there is no webhook. */
export const targetKinds = ["sendmail", "smtp", "gotify", "webhook"] as const;
export type TargetKind = (typeof targetKinds)[number];
/** Who made a target or a rule. `builtin`: Proxmox, and it is as it was. `modified-builtin`: it has been changed since, and removing it puts it back. */
export type Origin = "user-created" | "builtin" | "modified-builtin";

/** @property accounts of the server, `root@pam`, written to at the address each of them has @property sender empty: what the server is set to @property author `Proxmox VE` when it is empty */
export type Mail = { accounts: string[]; addresses: string[]; sender: string; author: string };
export const newMail = (): Mail => ({ accounts: [], addresses: [], sender: "", author: "" });
export const usualPorts = { tls: 465, starttls: 587, insecure: 25 } as const;
/** The mail server of a provider. @property port nothing: the usual one of the encryption @property user empty when it lets anybody send @property mail its sender cannot be empty */
export type Smtp = { server: string; port: number | null; encryption: keyof typeof usualPorts; user: string; mail: Mail };
/** How it gets there. `mail`: by the mail of the server itself. */
export type Route = { is: "mail"; mail: Mail } | { is: "smtp"; smtp: Smtp } | { is: "gotify"; server: string } | { is: "webhook"; webhook: Webhook };
export const kindOf = ({ is }: Route): TargetKind => (is === "mail" ? "sendmail" : is);
/** Where the server can send what it has to say. @property id `telephone`: a letter, then letters, digits, hyphens and underscores, 32 at most. Proxmox never changes it, and no rule can have the same @property comment what people call it: `Téléphone` */
export type Target = { id: string; comment: string; isOn: boolean; route: Route; origin: Origin };
/** What is typed once and never told again, by name: the token of a server, the password of a mailbox, the secrets of a webhook. One that was not typed stays as the server has it. */
export type Secrets = Record<string, string>;

export const severities = ["info", "notice", "warning", "error", /** The mail of the system, which does not say. */ "unknown"] as const;
export type Severity = (typeof severities)[number];
/** `among`, `pattern`: a field, `type`, `hostname` or `job-id`, and what it holds or an expression found somewhere in it. `hours`: `mon..fri 8:00-18:00`, often some `Hours`. `expression`: written in JSON, since version 9, and kept as it is. */
export type Condition = { is: "severity"; severities: Severity[] } | { is: "among"; field: string; values: string[] } | { is: "pattern"; field: string; pattern: string } | { is: "hours" | "expression"; text: string };
/** What goes where. Proxmox calls it a matcher. @property conditions without any, it takes everything @property isAnyEnough one condition is enough, instead of all of them @property isInverted takes what does not meet the conditions */
export type Rule = { id: string; comment: string; isOn: boolean; conditions: Condition[]; isAnyEnough: boolean; isInverted: boolean; targets: string[]; origin: Origin };
export const newRule = (rule: Partial<Rule> = {}): Rule => ({ id: "", comment: "", isOn: true, conditions: [], isAnyEnough: false, isInverted: false, targets: [], origin: "user-created", ...rule });

/** Some days of the week, from one time to another, in minutes. The end is never before the start: a night takes two of them. */
export type Hours = { days: number[]; start: number; end: number };
/** `8-12`, `sat,sun 9:30-17:00` */
export function readHours(text: string): Hours | undefined {
  const [, days, from, fromMinutes = "00", to, toMinutes = "00"] = text.match(/^\s*(?:([a-z.,]+)\s+)?(\d{1,2})(?::(\d{2}))?\s*-\s*(\d{1,2})(?::(\d{2}))?\s*$/i) ?? [], at = (hour: string, minutes: string) => rhythmOf(`${days ? `${days} ` : ""}${hour}:${minutes}`), start = from && at(from, fromMinutes), end = to && at(to, toMinutes);
  return start && end && start.time <= end.time ? { days: start.days, start: start.time, end: end.time } : undefined;
}
/** As Proxmox reads it. */
export const writeHours = ({ days, start, end }: Hours): string => `${scheduleOf({ is: "week", days, time: start })}-${clockOf(end)}`;

/** Everything a server has been told about telling: where, what goes there, and what there is to choose from. @property kinds what it can send with @property values what the fields of a notification can hold: the hosts, the scheduled backups */
export type Plan = { targets: Target[]; rules: Rule[]; kinds: TargetKind[]; values: { field: string; value: string; comment: string }[] };

const Entry = v.record(v.string(), v.unknown());
/** Each option as the list of its values, whichever way Proxmox tells it. */
const told = (entry: v.InferOutput<typeof Entry>): Options => optionsFrom(Object.fromEntries(Object.entries(entry).map(([name, value]) => [name, Array.isArray(value) ? value.map(String) : value === true ? "1" : value === false ? "0" : value === null || value === undefined ? "" : String(value)])));
const originIn = (entry: Options): Origin => (["builtin", "modified-builtin"] as const).find(origin => origin === entry.origin?.[0]) ?? "user-created";
const mailIn = (entry: Options): Mail => ({ accounts: entry["mailto-user"] ?? [], addresses: entry.mailto ?? [], sender: entry["from-address"]?.[0] ?? "", author: entry.author?.[0] ?? "" });
function readTarget(kind: TargetKind, entry: Options): Target {
  const one = (name: string) => entry[name]?.[0] ?? "", mode = one("mode"), port = one("port");
  const route: Route = kind === "sendmail" ? { is: "mail", mail: mailIn(entry) } : kind === "gotify" ? { is: "gotify", server: one("server") } : kind === "webhook" ? { is: "webhook", webhook: readWebhook(entry) }
    : { is: "smtp", smtp: { server: one("server"), port: port ? Number(port) : null, encryption: mode === "starttls" || mode === "insecure" ? mode : "tls", user: one("username"), mail: mailIn(entry) } };
  return { id: one("name"), comment: one("comment"), isOn: one("disable") !== "1", route, origin: originIn(entry) };
}
const listed = (words: string) => words.split(",").map(word => word.trim());
function readRule(entry: Options): Rule {
  const conditions = [
    ...(entry["match-severity"] ?? []).map((words): Condition => ({ is: "severity", severities: listed(words).map(word => v.parse(v.picklist(severities), word)) })),
    ...(entry["match-field"] ?? []).map((words): Condition => { const [, kind, field, value] = v.parse(v.tupleWithRest([text, text, text, text], v.unknown()), words.match(/^(exact|regex):([^=]+)=(.*)$/)); return kind === "regex" ? { is: "pattern", field, pattern: value } : { is: "among", field, values: listed(value) }; }),
    ...(entry["match-calendar"] ?? []).map((text): Condition => ({ is: "hours", text })), ...(entry.expression ?? []).map((text): Condition => ({ is: "expression", text })),
  ];
  return { id: entry.name?.[0] ?? "", comment: entry.comment?.[0] ?? "", isOn: entry.disable?.[0] !== "1", conditions, isAnyEnough: entry.mode?.[0] === "any", isInverted: entry["invert-match"]?.[0] === "1", targets: entry.target ?? [], origin: originIn(entry) };
}

const root = ["cluster", "notifications"], entries = (answer: unknown) => v.parse(v.array(Entry), answer).map(told);
/** By name, Proxmox's own last. */
const inOrder = (a: { origin: Origin; id: string }, b: { origin: Origin; id: string }) => Number(a.origin !== "user-created") - Number(b.origin !== "user-created") || a.id.localeCompare(b.id, "fr");
export async function readingPlan(link: Link): Promise<Plan> {
  const names = await link.get([...root, "endpoints"], answer => entries(answer).flatMap(({ name = [] }) => name)), kinds = targetKinds.filter(kind => names.includes(kind));
  const [targets, rules, values] = await Promise.all([
    Promise.all(kinds.map(kind => link.get([...root, "endpoints", kind], answer => entries(answer).map(entry => readTarget(kind, entry))))), link.get([...root, "matchers"], answer => entries(answer).map(readRule)),
    // Only there to choose from: a server that cannot tell them can still be set.
    attempt(() => link.get([...root, "matcher-field-values"], answer => entries(answer).map(({ field = [], value = [], comment = [] }) => ({ field: field[0] ?? "", value: value[0] ?? "", comment: comment[0] ?? "" })))),
  ]);
  return { kinds, targets: targets.flat().sort(inOrder), rules: rules.sort(inOrder), values: "value" in values ? values.value : [] };
}

const mailOptions = ({ accounts, addresses, sender, author }: Mail) => ({ "mailto-user": accounts, mailto: addresses, "from-address": sender, author });
/** With the names of the secrets that are kept apart: see `optionsBetween`. */
function targetOptions({ comment, isOn, route }: Target, typed: Secrets = {}): { options: Options; secrets: Secrets } {
  const common = { comment, disable: isOn ? "" : "1" };
  switch (route.is) {
    case "mail": return { options: optionsFrom({ ...common, ...mailOptions(route.mail) }), secrets: {} };
    case "smtp": { const { server, port, encryption, user, mail } = route.smtp; return { options: optionsFrom({ ...common, ...mailOptions(mail), server, port, mode: encryption, username: user }), secrets: user ? { password: typed.password ?? "" } : {} }; }
    case "gotify": return { options: optionsFrom({ ...common, server: route.server }), secrets: { token: typed.token ?? "" } };
    case "webhook": return { options: optionsFrom({ ...common, ...webhookOptions(route.webhook, typed) }), secrets: {} };
  }
}
const targetPath = ({ id, route }: Target) => [...root, "endpoints", kindOf(route), id];
export async function addTarget(link: Link, target: Target, typed: Secrets): Promise<void> {
  const { options, secrets } = targetOptions(target, typed);
  await link.send("POST", targetPath(target).slice(0, -1), { name: target.id, ...optionsBetween({}, options, secrets) });
}
/** Only sends what differs, and the secrets that were typed. */
export async function changeTarget(link: Link, old: Target, target: Target, typed: Secrets = {}): Promise<void> {
  const { options, secrets } = targetOptions(target, typed), before = targetOptions(old), change: Carried = optionsBetween(before.options, options, secrets);
  // Somebody who signs in no longer has no password either.
  const gone = [...[change.delete ?? []].flat(), ...Object.keys(before.secrets).filter(name => !(name in secrets))];
  if (gone.length) change.delete = gone.sort();
  if (Object.keys(change).length) await link.send("PUT", targetPath(old), change);
}
/** Proxmox keeps one that a rule leads to. Its own comes back as it was. */
export const removeTarget = async (link: Link, target: Target): Promise<void> => void (await link.send("DELETE", targetPath(target)));
/** Sends a trial, whether the target is on or not. Returns once it has left, and throws why it did not. */
export const testTarget = async (link: Link, id: string): Promise<void> => void (await link.send("POST", [...root, "targets", id, "test"]));

export const ruleOptions = ({ comment, isOn, isAnyEnough, isInverted, targets, conditions }: Rule): Options => optionsFrom({
  comment, disable: isOn ? "" : "1", mode: isAnyEnough ? "any" : "all", "invert-match": isInverted ? "1" : "", target: targets,
  "match-severity": conditions.flatMap(condition => (condition.is === "severity" ? [severities.filter(severity => condition.severities.includes(severity)).join(",")] : [])),
  "match-field": conditions.flatMap(condition => (condition.is === "among" ? [`exact:${condition.field}=${condition.values.join(",")}`] : condition.is === "pattern" ? [`regex:${condition.field}=${condition.pattern}`] : [])),
  "match-calendar": conditions.flatMap(condition => (condition.is === "hours" ? [condition.text] : [])), expression: conditions.flatMap(condition => (condition.is === "expression" ? [condition.text] : [])),
});
export const addRule = async (link: Link, rule: Rule): Promise<void> => void (await link.send("POST", [...root, "matchers"], { name: rule.id, ...optionsBetween({}, ruleOptions(rule)) }));
export async function changeRule(link: Link, old: Rule, rule: Rule): Promise<void> {
  const change = optionsBetween(ruleOptions(old), ruleOptions(rule));
  if (Object.keys(change).length) await link.send("PUT", [...root, "matchers", old.id], change);
}
/** Proxmox's own comes back as it was. */
export const removeRule = async (link: Link, id: string): Promise<void> => void (await link.send("DELETE", [...root, "matchers", id]));

/** What Proxmox tells of by itself. */
export const events = {
  failedBackup: { type: "vzdump", severity: "error" }, doneBackup: { type: "vzdump", severity: "info" }, failedReplication: { type: "replication", severity: "error" }, lostHost: { type: "fencing", severity: "error" }, updates: { type: "package-updates", severity: "info" }, systemMail: { type: "system-mail", severity: "unknown" },
} as const satisfies Record<string, { type: string; severity: Severity }>;
export type Event = keyof typeof events;
/** A server alone neither copies its machines to another, nor is isolated from any. */
export const possibleEvents = (hosts: string[]): Event[] => (Object.keys(events) as Event[]).filter(event => hosts.length > 1 || (event !== "failedReplication" && event !== "lostHost"));

/** One event, as the rules see it. */
type Occurrence = { severity: Severity; fields: Record<string, string>; day: number; minutes: number };
const found = (pattern: string, value: string) => { try { return new RegExp(pattern).test(value); } catch { return false; } };
function isMet(condition: Condition, { severity, fields, day, minutes }: Occurrence): boolean {
  switch (condition.is) {
    case "severity": return condition.severities.includes(severity);
    case "among": return condition.values.includes(fields[condition.field] ?? "\0");
    case "pattern": return fields[condition.field] !== undefined && found(condition.pattern, fields[condition.field]!);
    case "hours": { const hours = readHours(condition.text); return !hours || (hours.days.includes(day) && hours.start <= minutes && minutes <= hours.end); }
    // For Proxmox to say. Nobody is alarmed for what is not known.
    case "expression": return true;
  }
}
/** As Proxmox decides it. */
function takes({ conditions, isAnyEnough, isInverted }: Rule, occurrence: Occurrence): boolean {
  // Without a condition, nothing is inverted either.
  return !conditions.length || (isAnyEnough ? conditions.some(condition => isMet(condition, occurrence)) : conditions.every(condition => isMet(condition, occurrence))) !== isInverted;
}
/** Just before, at, and just after each hour it looks at, on every day. */
const momentsOf = ({ conditions }: Rule) => conditions.flatMap(condition => { const hours = condition.is === "hours" ? readHours(condition.text) : undefined; return hours ? [1, 2, 3, 4, 5, 6, 7].flatMap(day => [hours.start - 1, hours.start, hours.end, hours.end + 1].filter(minutes => minutes >= 0 && minutes < 1440).map(minutes => ({ day, minutes }))) : []; });
/** Whether at least one rule that is on leads there. */
export const reaches = ({ rules }: Plan, target: string): boolean => rules.some(({ isOn, targets }) => isOn && targets.includes(target));
/** How often somebody hears of an event that happens on one of these hosts. `sometimes`: not at every hour, not from every host, or not for every job. */
export function audienceOf({ targets, rules, values }: Plan, event: Event, hosts: string[]): "nobody" | "sometimes" | "always" {
  const open = targets.filter(({ isOn }) => isOn).map(({ id }) => id), useful = rules.filter(rule => rule.isOn && rule.targets.some(target => open.includes(target))), { type, severity } = events[event];
  // A backup made by hand has no job.
  const jobs = [undefined, ...(type === "vzdump" ? values.filter(({ field }) => field === "job-id").map(({ value }) => value) : [])], moments = [{ day: 1, minutes: 0 }, ...useful.flatMap(momentsOf)];
  const heard = hosts.flatMap(hostname => jobs.flatMap(job => moments.map(moment => useful.some(rule => takes(rule, { severity, fields: { type, hostname, ...(job ? { "job-id": job } : {}) }, ...moment })))));
  return heard.every(Boolean) ? "always" : heard.some(Boolean) ? "sometimes" : "nobody";
}
