import { type Condition, type Event, events, type Mail, type Plan, readHours, type Route, type Rule, newRule, type Secrets, type Severity, type Smtp, type Target } from "../../proxmox/notifications.ts";
import { failedBackup, filled, type Recipe, recipeOf, secretIn, TemplateFlaw, type Webhook, webhookFrom } from "../../proxmox/webhook.ts";
import { type MetricKind, type MetricServer, newInflux } from "../../proxmox/metrics.ts";
import { spelled } from "../../words/french.ts";
import { nameFlaw } from "../accounts/words.ts";
import { type Channel, channelOf, channels, mailOf, titleOf, usualRoute } from "./channels.ts";
import { knownKinds } from "./words.ts";

const isSame = (a: unknown, b: unknown) => JSON.stringify(a) === JSON.stringify(b);
/** `Téléphone de Paul` makes `telephone-de-paul`, and `telephone-de-paul-2` when that is taken: targets and rules share their names. */
export function freeName({ targets, rules }: Plan, words: string): string {
  const taken = new Set([...targets, ...rules].map(({ id }) => id)), short = spelled(words).toLowerCase().replace(/^[^a-z]+/, "").slice(0, 28), name = short.length < 2 ? "destination" : short;
  for (let rank = 1; ; rank += 1) { const candidate = rank === 1 ? name : `${name}-${rank}`; if (!taken.has(candidate)) return candidate; }
}

// A destination

/** What is asked of one channel. @property typed what Proxmox never tells again, by name @property recipients mail addresses, as they are being typed */
export type Form = { route: Route; typed: Secrets; recipients: string };
/** What goes there from the start. The rules say it afterwards. */
export const starts = { failedBackups: "Les sauvegardes ratées", failures: "Tout ce qui échoue", everything: "Tout", nothing: "Rien" } as const;
/** What is typed about a destination. @property origin nothing for a new one @property forms one for each channel: going back to one that was left loses nothing */
export type TargetDraft = { origin: Target | undefined; channel: Channel; start: keyof typeof starts; name: string | undefined; forms: Partial<Record<Channel, Form>> };

export function newTarget(channel: Channel): TargetDraft {
  const letters = "abcdefghjkmnpqrstuvwxyz23456789", chance = Array.from(crypto.getRandomValues(new Uint8Array(10)), byte => letters[byte % letters.length]).join("");
  // Whoever knows the topic reads it: nobody has to guess it.
  return { origin: undefined, channel, start: "failedBackups", name: undefined, forms: { ntfy: { route: usualRoute("ntfy"), typed: { topic: `proxmox-${chance}` }, recipients: "" } } };
}
export const draftOfTarget = (target: Target): TargetDraft => { const channel = channelOf(target.route); return { origin: target, channel, start: "nothing", name: titleOf(target), forms: { [channel]: { route: target.route, typed: {}, recipients: mailOf(target.route)?.addresses.join(", ") ?? "" } } }; };
export const formOf = ({ channel, forms }: TargetDraft): Form => forms[channel] ?? { route: usualRoute(channel), typed: {}, recipients: "" };
export const withForm = (draft: TargetDraft, news: Partial<Form>): TargetDraft => ({ ...draft, forms: { ...draft.forms, [draft.channel]: { ...formOf(draft), ...news } } });
export const nameOfTarget = ({ name, channel }: TargetDraft): string => name ?? channels[channel].usualName;
/** The ready-made webhook it is, unless it is written by hand. */
export const recipeIn = (draft: TargetDraft): Recipe | undefined => { const { route } = formOf(draft); return draft.channel !== "webhook" && route.is === "webhook" ? recipeOf(route.webhook) : undefined; };
export const withRecipe = (draft: TargetDraft, recipe: Recipe): TargetDraft => withForm(draft, { route: { is: "webhook", webhook: webhookFrom(recipe) } });
/** The same webhook, to be written by hand from now on. */
export const openedByHand = (draft: TargetDraft): TargetDraft => ({ ...draft, channel: "webhook", forms: { ...draft.forms, webhook: { ...formOf(draft), typed: secretsOf(draft) } } });

/** Several mail addresses on one line, however they are separated. Nothing when one of them is not whole. */
export function readAddresses(text: string): string[] | undefined {
  const addresses = text.split(/[,;\s]+/).filter(Boolean);
  return addresses.every(address => /^[^@]+@[^@]+$/.test(address)) ? addresses : undefined;
}
export const addressesFlaw = (text: string, isAlone = false): string | undefined => { const read = readAddresses(text); return !read ? "Une adresse complète, comme moi@example.org" : isAlone && read.length > 1 ? "Une seule adresse" : undefined; };

const withoutEnd = (address: string) => address.replace(/\/$/, "");
function routeOf(draft: TargetDraft): Route {
  const { route, recipients } = formOf(draft), addresses = readAddresses(recipients) ?? [];
  switch (route.is) {
    case "mail": return { is: "mail", mail: { ...route.mail, addresses } };
    case "smtp": return { is: "smtp", smtp: { ...route.smtp, mail: { ...route.smtp.mail, addresses } } };
    case "gotify": return { is: "gotify", server: withoutEnd(route.server) };
    case "webhook": { const recipe = recipeOf(route.webhook); return recipe?.service === "ntfy" ? { is: "webhook", webhook: webhookFrom({ ...recipe, server: withoutEnd(recipe.server) }) } : route; }
  }
}
export function targetOf(draft: TargetDraft, plan: Plan): Target {
  const { origin } = draft, name = nameOfTarget(draft);
  // Proxmox knows its own by its words: they stay as long as nobody chose others.
  return { id: origin?.id ?? freeName(plan, name), comment: origin && name === titleOf(origin) ? origin.comment : name, isOn: origin?.isOn ?? true, route: routeOf(draft), origin: origin?.origin ?? "user-created" };
}
/** Discord and Slack give a whole address: only the end of it is secret, and sent. */
export function secretsOf(draft: TargetDraft): Secrets {
  const { typed } = formOf(draft), service = recipeIn(draft)?.service, secret = service && secretIn(service, typed.token ?? "");
  return secret ? { ...typed, token: secret } : typed;
}
/** What leads there from the start. */
export function firstRule({ start }: TargetDraft, target: Target, plan: Plan): Rule | undefined {
  const { rule } = ruleTelling(["failedBackup"], plan, target.id), conditions: Record<typeof start, Condition[]> = { failedBackups: rule.conditions, failures: [{ is: "severity", severities: ["warning", "error"] }], everything: [], nothing: [] };
  return start === "nothing" ? undefined : finished({ origin: undefined, rule: { ...rule, conditions: conditions[start] } }, plan);
}

/** Whether the server has it: left empty, it stays. */
export function isKept({ origin }: TargetDraft, secret: string): boolean {
  const route = origin?.route;
  return route?.is === "smtp" ? !!route.smtp.user : route?.is === "gotify" || (route?.is === "webhook" && route.webhook.secrets.includes(secret));
}
/** In a field for a secret the server may already have. */
export const promptFor = (draft: TargetDraft, secret: string, example: string): string => (isKept(draft, secret) ? "Inchangé" : example);
/** `https://gotify.example.com`, with whatever follows. */
export const addressFlaw = (text: string): string | undefined => (!text || /^https?:\/\/[\w.\-[\]:]+(\/.*)?$/is.test(text) ? undefined : "https://".startsWith(text) || "http://".startsWith(text) ? "Une adresse complète, comme https://example.org" : "Une adresse commence par https:// ou http://");
export function secretFlaw({ service }: Recipe, name: string, text: string): string | undefined {
  if (!text) return undefined;
  switch (service) {
    case "discord": return secretIn(service, text) ? undefined : "L’adresse entière, qui commence par https://discord.com/api/webhooks/";
    case "slack": return secretIn(service, text) ? undefined : "L’adresse entière, qui commence par https://hooks.slack.com/services/";
    case "ntfy": return name === "topic" ? (/^[\w-]{1,64}$/.test(text) ? undefined : "Lettres sans accent, chiffres et tirets, 64 au plus") : /\s/.test(text) ? "Sans espace" : undefined;
    case "telegram": return name === "chat" ? (/^(-?\d+|@\w+)$/.test(text) ? undefined : "Un nombre, ou @ et le nom d’un canal") : /^\d+:[\w-]{20,}$/.test(text) ? undefined : "Un nombre, deux-points, et une suite de lettres";
  }
}
export const headerFlaw = (name: string): string | undefined => (!name || /^[\w!#$%&'*+.^`|~-]+$/.test(name) ? undefined : "Sans espace ni accent");
/** What would keep it from leaving. */
export function flawOfWebhook(webhook: Webhook): TemplateFlaw | undefined {
  try { filled(webhook, failedBackup("web", "pve")); } catch (error) { if (error instanceof TemplateFlaw) return error; throw error; }
  return undefined;
}
export const templateWords = ({ is, about }: TemplateFlaw): string =>
  ({ unclosed: `${about} n’est pas fermé`, unknownValue: about.startsWith("secrets.") ? `Il manque le secret ${about.slice(8)}` : `${about} n’existe pas dans une notification`, unknownHelper: `Proxmox ne connaît pas ${about}`, elaborate: `${about}\u00A0: pas d’aperçu possible, l’essai dira si Proxmox le comprend` })[is];
export const targetNameFlaw = (draft: TargetDraft, { targets }: Plan): string | undefined => (targets.some(target => target.id !== draft.origin?.id && titleOf(target) === nameOfTarget(draft)) ? "Ce nom est déjà pris" : undefined);
/** Whether nothing is missing. What is wrong is said under each field. */
export function isTargetFilled(draft: TargetDraft): boolean {
  const { route, typed, recipients } = formOf(draft), isKnown = (secret: string) => !!typed[secret] || isKept(draft, secret), recipe = recipeIn(draft), hasRecipient = !!recipients.trim() || !!mailOf(route)?.accounts.length;
  if (!nameOfTarget(draft) || (draft.origin && isSame(draft, draftOfTarget(draft.origin)))) return false;
  switch (route.is) {
    case "mail": return hasRecipient;
    case "smtp": return !!route.smtp.mail.sender && !!route.smtp.server && hasRecipient && (!route.smtp.user || isKnown("password"));
    case "gotify": return !!route.server && isKnown("token");
    case "webhook": {
      const { address, headers, secrets } = route.webhook, flaw = flawOfWebhook(route.webhook);
      return recipe ? (recipe.service !== "ntfy" || !!recipe.server) && secrets.every(isKnown) : !!address && headers.every(({ name }) => name) && secrets.every(name => name && isKnown(name)) && new Set(secrets).size === secrets.length && (!flaw || flaw.is === "elaborate");
    }
  }
}

/** The mail server of a usual provider, known by the end of an address. @property wantsOwnPassword it wants one made for this use, not the usual one */
export type Provider = { server: string; encryption: Smtp["encryption"]; wantsOwnPassword: boolean };
export function providerOf(address: string): Provider | undefined {
  const known: [names: string[], server: string, encryption: Smtp["encryption"], wantsOwnPassword: boolean][] = [
    [["gmail.com", "googlemail.com"], "smtp.gmail.com", "tls", true], [["icloud.com", "me.com", "mac.com"], "smtp.mail.me.com", "starttls", true], [["yahoo.fr", "yahoo.com"], "smtp.mail.yahoo.com", "tls", true], [["orange.fr", "wanadoo.fr"], "smtp.orange.fr", "tls", false],
    [["free.fr"], "smtp.free.fr", "tls", false], [["sfr.fr", "neuf.fr"], "smtp.sfr.fr", "tls", false], [["laposte.net"], "smtp.laposte.net", "tls", false],
  ], end = address.split("@")[1]?.toLowerCase() ?? "", [, server, encryption, wantsOwnPassword] = known.find(([names]) => names.includes(end)) ?? [];
  return server ? { server, encryption: encryption!, wantsOwnPassword: wantsOwnPassword! } : undefined;
}
export const withSmtp = (draft: TargetDraft, news: Partial<Smtp>): TargetDraft => { const { route } = formOf(draft); return route.is === "smtp" ? withForm(draft, { route: { is: "smtp", smtp: { ...route.smtp, ...news } } }) : draft; };
export function withMail(draft: TargetDraft, news: Partial<Mail>): TargetDraft {
  const { route } = formOf(draft);
  return route.is === "mail" ? withForm(draft, { route: { is: "mail", mail: { ...route.mail, ...news } } }) : route.is === "smtp" ? withSmtp(draft, { mail: { ...route.smtp.mail, ...news } }) : draft;
}
/** An address says nearly everything: who signs in, where, and who reads it. What was chosen otherwise stays. */
export function writtenFrom(draft: TargetDraft, address: string): TargetDraft {
  const { route, recipients } = formOf(draft);
  if (route.is !== "smtp") return draft;
  const { smtp } = route, old = smtp.mail.sender, provider = providerOf(address);
  const news: Partial<Smtp> = { user: smtp.user === old ? address : smtp.user, mail: { ...smtp.mail, sender: address }, ...(provider ? { server: provider.server, encryption: provider.encryption, port: null } : smtp.server === providerOf(old)?.server ? { server: "" } : {}) };
  return withForm(withSmtp(draft, news), { recipients: recipients === old ? address : recipients });
}

// A rule

/** What is typed about a rule. A new one has no name before it is sent. */
export type RuleDraft = { origin: Rule | undefined; rule: Rule };
/** One that tells of these events, and of nothing else when it can be said. @param target nothing for the one that is most likely to be read, somebody's own */
export function ruleTelling(told: Event[], plan: Plan, target = plan.targets.find(({ isOn }) => isOn)?.id): RuleDraft {
  const kinds = Object.keys(knownKinds).filter(kind => told.some(event => events[event].type === kind)), found = new Set<Severity>(told.map(event => events[event].severity));
  // Backups are the only ones that go well or not.
  return { origin: undefined, rule: newRule({ targets: target ? [target] : [], conditions: [{ is: "among", field: "type", values: kinds }, ...(found.size === 1 ? [{ is: "severity" as const, severities: [...found] }] : [])] }) };
}
export const finished = ({ origin, rule }: RuleDraft, plan: Plan): Rule => (origin ? rule : { ...rule, id: freeName(plan, `regle ${rule.targets[0] ?? ""}`) });
export const patternFlaw = (pattern: string): string | undefined => { try { new RegExp(pattern); return undefined; } catch { return "Une expression régulière, comme ^backup-"; } };
const hoursIn = (rule: Rule | undefined) => rule?.conditions.find(({ is }) => is === "hours") as Extract<Condition, { text: string }> | undefined;
export const isRuleReady = ({ origin, rule }: RuleDraft): boolean => !isSame(origin, rule) && rule.targets.length > 0 && rule.conditions.every(condition => {
  switch (condition.is) {
    case "severity": return condition.severities.length > 0;
    case "among": return condition.values.length > 0;
    case "pattern": return !!condition.pattern && !patternFlaw(condition.pattern);
    // What Proxmox takes and this does not read can stay.
    case "hours": return !!readHours(condition.text) || condition.text === hoursIn(origin)?.text;
    case "expression": return true;
  }
});
/** Puts a condition in place of the one that is like it, or takes that one away. */
const replaced = (rule: Rule, next: Condition | undefined, isIt: (condition: Condition) => boolean): Rule => {
  const at = rule.conditions.findIndex(isIt), { conditions } = rule;
  return { ...rule, conditions: at < 0 ? [...conditions, ...(next ? [next] : [])] : next ? conditions.with(at, next) : conditions.toSpliced(at, 1) };
};
/** The values one condition lets through. Nothing: whatever they are. */
export const valuesOf = ({ conditions }: Rule, field: string): string[] | undefined => conditions.flatMap(condition => (condition.is === "among" && condition.field === field ? [condition.values] : []))[0];
export const withValues = (rule: Rule, field: string, values: string[] | undefined): Rule => replaced(rule, values && { is: "among", field, values }, condition => condition.is === "among" && condition.field === field);
export const severitiesOf = ({ conditions }: Rule): Severity[] | undefined => conditions.flatMap(condition => (condition.is === "severity" ? [condition.severities] : []))[0];
export const withSeverities = (rule: Rule, severities: Severity[] | undefined): Rule => replaced(rule, severities && { is: "severity", severities }, ({ is }) => is === "severity");
/** Nothing: at any time. */
export const hoursOf = (rule: Rule): string | undefined => hoursIn(rule)?.text;
export const withHours = (rule: Rule, text: string | undefined): Rule => replaced(rule, text === undefined ? undefined : { is: "hours", text }, ({ is }) => is === "hours");

// A database for the figures

/** What is typed about one. @property port nothing: the usual one */
export type MetricDraft = { origin: MetricServer | undefined; name: string; server: string; port: number | null; kind: MetricKind; packetSize: number | null; patience: number | null; token: string };
export const metricDraft = (origin?: MetricServer): MetricDraft => ({ origin, name: origin?.id ?? "", server: origin?.server ?? "", port: origin?.port ?? null, kind: origin?.kind ?? newInflux(), packetSize: origin?.packetSize ?? null, patience: origin?.patience ?? null, token: "" });
export const usualPort = ({ kind }: MetricDraft): number => (kind.is === "influxdb" ? (kind.influx.transport === "udp" ? 8089 : 8086) : 2003);
/** By packets: nobody ever answers. */
export const isBlind = ({ kind }: MetricDraft): boolean => (kind.is === "influxdb" ? kind.influx.transport === "udp" : kind.is === "graphite" && !kind.isTCP);
export const metricsOf = (draft: MetricDraft): MetricServer => ({ id: draft.origin?.id ?? draft.name, isOn: draft.origin?.isOn ?? true, server: draft.server, port: draft.port ?? usualPort(draft), kind: draft.kind, packetSize: draft.packetSize, patience: draft.patience });
export const metricNameFlaw = ({ origin, name }: MetricDraft, taken: string[]): string | undefined => (origin || !name ? undefined : name.length === 1 ? "Deux caractères au moins" : !/^\p{L}/u.test(name) ? "Une lettre d’abord" : nameFlaw(name, taken));
export const metricServerFlaw = (server: string): string | undefined => (/[\s/]/.test(server) ? "Un nom ou une adresse, sans http://" : undefined);
export const isMetricReady = (draft: MetricDraft): boolean => !!draft.server && !!(draft.origin || draft.name) && (!isSame(metricsOf(draft), draft.origin) || !!draft.token);
