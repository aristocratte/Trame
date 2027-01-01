import { BellDot, Hash, Link, type LucideIcon, Mail, MessagesSquare, Send, Server, Smartphone } from "lucide-react";
import type { Account } from "../../proxmox/accounts.ts";
import { kindOf, newMail, type Plan, type Route, type Target, type TargetKind } from "../../proxmox/notifications.ts";
import { newWebhook, recipeOf, webhookFrom } from "../../proxmox/webhook.ts";

/** What a destination is to people. To Proxmox, the first four are webhooks. */
export const channels = {
  ntfy: { title: "ntfy", usualName: "Téléphone", icon: Smartphone, help: "Une app gratuite pour iPhone et Android, sans compte" }, discord: { title: "Discord", usualName: "Discord", icon: MessagesSquare, help: "Dans un salon Discord" },
  telegram: { title: "Telegram", usualName: "Telegram", icon: Send, help: "Par un bot Telegram" }, slack: { title: "Slack", usualName: "Slack", icon: Hash, help: "Dans un canal Slack" }, gotify: { title: "Gotify", usualName: "Gotify", icon: BellDot, help: "Par votre serveur Gotify" },
  smtp: { title: "Mail", usualName: "Mail", icon: Mail, help: "Par votre fournisseur, comme Gmail ou Orange (SMTP)" }, mail: { title: "Mail du serveur", usualName: "Mail du serveur", icon: Server, help: "Envoyé par le serveur lui-même (sendmail). Depuis une box, il finit souvent dans les indésirables." },
  webhook: { title: "Webhook", usualName: "Webhook", icon: Link, help: "N’importe quelle adresse web, avec une requête écrite à la main" },
} as const satisfies Record<string, { title: string; usualName: string; icon: LucideIcon; help: string }>;
export type Channel = keyof typeof channels;
export const allChannels = Object.keys(channels) as Channel[];

export const channelOf = (route: Route): Channel => (route.is === "webhook" ? (recipeOf(route.webhook)?.service ?? "webhook") : route.is);
/** Filled in as well as it can be before anything is typed. */
export function usualRoute(channel: Channel): Route {
  switch (channel) {
    case "ntfy": return { is: "webhook", webhook: webhookFrom({ service: "ntfy", server: "https://ntfy.sh", hasToken: false, hasDetails: true }) };
    case "discord": case "slack": case "telegram": return { is: "webhook", webhook: webhookFrom({ service: channel, hasDetails: true }) };
    case "gotify": return { is: "gotify", server: "" };
    case "smtp": return { is: "smtp", smtp: { server: "", port: null, encryption: "tls", user: "", mail: newMail() } };
    case "mail": return { is: "mail", mail: newMail() };
    case "webhook": return { is: "webhook", webhook: newWebhook({ headers: [{ name: "Content-Type", value: "application/json" }], body: '{\n  "title": "{{ escape title }}",\n  "text": "{{ escape message }}"\n}' }) };
  }
}
/** Those this server can send through. Before version 8.3, it knows no webhook. */
export const channelsOf = ({ kinds }: Plan): Channel[] => allChannels.filter(channel => (kinds as TargetKind[]).includes(kindOf(usualRoute(channel))));

/** What people call it. Proxmox describes its own in English. */
export const titleOf = ({ id, comment, origin }: Target): string => (origin !== "user-created" && comment.startsWith("Send mails to root@pam") ? "Mail de root" : comment || id);
/** For the two that are mails. */
export const mailOf = (route: Route) => (route.is === "mail" ? route.mail : route.is === "smtp" ? route.smtp.mail : undefined);
const hostIn = (address: string) => address.replace(/^\w+:\/\//, "").split("/")[0]!;
/** Where it goes, without anything secret: `ntfy.sh`, `moi@example.com`. @param accounts those of the server, each with the address it has */
export function placeOf({ route }: Target, accounts: Account[]): string {
  const mail = mailOf(route);
  return mail ? [...mail.accounts.map(id => accounts.find(account => account.id === id)?.mail || id), ...mail.addresses].join(", ") : hostIn(route.is === "gotify" ? route.server : route.is === "webhook" ? route.webhook.address : "");
}
/** Why nothing would arrive. */
export function silenceOf({ route }: Target, accounts: Account[]): string | undefined {
  if (route.is !== "mail" || route.mail.addresses.length) return undefined;
  const silent = route.mail.accounts.filter(id => accounts.some(account => account.id === id && !account.mail));
  return silent.length === route.mail.accounts.length ? `${silent.join(", ")} n’a pas d’adresse mail` : undefined;
}
