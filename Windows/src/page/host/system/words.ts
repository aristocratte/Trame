import {
  Bell, Box, CalendarClock, ChartNoAxesCombined, Clock, FileText, FolderCog, Globe, Heart, type LucideIcon, Mail, MemoryStick, Monitor, MonitorPlay, Network, ScrollText, Settings, Shield, ShieldHalf, SquareTerminal, TextAlignStart, Timer, Waypoints, Zap,
} from "lucide-react";
import { amount, coarse } from "../../design/format.ts";
import { isOff, type HostClock } from "../../proxmox/hostClock.ts";
import { addressInHosts, faultsInHosts } from "../../proxmox/hostNames.ts";
import type { JournalLine } from "../../proxmox/journal.ts";
import { isRunning, type Service } from "../../proxmox/services.ts";
import { type LimitedWork, limitedWorks, limitOf, numbersOf, type ServerOptions, shutdownPolicies, type TagColor, tagFreedoms, type TagShape } from "../../proxmox/serverOptions.ts";
import type { Subscription } from "../../proxmox/subscription.ts";
import { hostFlaw, isHostName } from "../../proxmox/typed.ts";

/** What a service does, and what is lost when it stops. In the order they are looked for. */
const known: [id: string, title: string, icon: LucideIcon, loss: string][] = [
  ["pveproxy", "Interface web et API", Globe, "Plus personne n’entrerait dans Proxmox, ni l’interface web ni Trame."], ["pvedaemon", "Exécution des actions", Zap, "Proxmox ne ferait plus rien de ce qu’on lui demande."],
  ["pve-cluster", "Configuration de Proxmox", FolderCog, "Les réglages des machines ne seraient plus lisibles, et plus personne n’entrerait dans Proxmox."],
  ["tailscaled", "Tailscale", Network, "Le serveur quitte Tailscale. Si Trame passe par là, elle le perd, et il faudra un écran et un clavier branchés dessus pour revenir."], ["sshd", "Accès SSH", SquareTerminal, "Plus personne n’entre en SSH, même pour réparer. Trame, elle, passe par l’interface web et continue."],
  ["pvescheduler", "Sauvegardes planifiées", CalendarClock, "Les sauvegardes planifiées et les réplications ne partent plus."], ["pvestatd", "Mesures et états", ChartNoAxesCombined, "Les courbes s’arrêtent, et l’état des machines n’est plus à jour."],
  ["pve-firewall", "Pare-feu", Shield, "Les règles du serveur et des machines ne sont plus appliquées\u00A0: tout ce qu’elles ferment s’ouvre."], ["proxmox-firewall", "Pare-feu nftables", ShieldHalf, "Les règles des serveurs réglés sur nftables ne sont plus appliquées."],
  ["pvefw-logger", "Journal du pare-feu", ScrollText, "Ce que le pare-feu bloque n’est plus noté."], ["postfix", "Envoi des courriels", Mail, "Les courriels du serveur ne partent plus, ceux des sauvegardes compris."], ["pve-notify-worker", "Envoi des notifications", Bell, "Les notifications ne partent plus."],
  ["chrony", "Mise à l’heure", Clock, "L’horloge dérive peu à peu. Les codes à usage unique finissent par être refusés."], ["systemd-timesyncd", "Mise à l’heure", Clock, "L’horloge dérive peu à peu. Les codes à usage unique finissent par être refusés."], ["cron", "Commandes planifiées", Timer, "Les commandes planifiées de Linux ne partent plus."],
  ["ksmtuned", "Mémoire partagée entre VM", MemoryStick, "Les VM ne partagent plus la mémoire qu’elles ont en commun\u00A0: elles en prennent davantage."], ["lxcfs", "Ressources vues des conteneurs", Box, "Les conteneurs allumés peuvent planter\u00A0: ils y lisent leur mémoire et leurs processeurs."],
  ["pve-lxc-syscalld", "Appels système des conteneurs", Box, "Quelques fonctions des conteneurs, comme créer des périphériques, sont refusées."], ["qmeventd", "Arrêts des VM", Monitor, "Une VM qui s’éteint d’elle-même n’est plus rangée proprement."], ["spiceproxy", "Consoles SPICE", MonitorPlay, "Les consoles SPICE ne s’ouvrent plus. Celles de Trame, si."],
  ["corosync", "Liaison entre serveurs", Waypoints, "Ce serveur quitte le groupe\u00A0: les réglages n’y changent plus, et ses machines peuvent être arrêtées."], ["pve-ha-crm", "Haute disponibilité, le groupe", Heart, "Personne ne décide plus où relancer les machines d’un serveur en panne."],
  ["pve-ha-lrm", "Haute disponibilité, ce serveur", Heart, "Les machines en haute disponibilité quittent ce serveur, ou ne sont plus surveillées."], ["systemd-journald", "Journal du système", TextAlignStart, "Plus rien n’est noté\u00A0: une panne ne laisserait aucune trace."], ["syslog", "Journal en fichiers", FileText, "Le journal n’est plus copié dans /var/log."],
];
export function serviceWords({ id, summary }: Service): { title: string; icon: LucideIcon; loss: string } {
  const [, title = id, icon = Settings, loss = summary] = known.find(([name]) => name === id) ?? [];
  return { title, icon, loss };
}
/** It ties servers together: alone, one has no use for it, and it does not start. @param count how many servers there are */
export const isNeedless = ({ id, state }: Service, count: number): boolean => id === "corosync" && count < 2 && state === "stopped";
/** Off, when it should have started with the server. */
export const isMissing = ({ state, startsWithHost }: Service): boolean => state === "stopped" && startsWithHost === true;
export const serviceStatus = (service: Service): { text: string; tint: string | undefined } => ({
  running: { text: "En marche", tint: "var(--good)" }, finished: { text: "Fait", tint: "var(--good)" }, stopped: { text: "À l’arrêt", tint: isMissing(service) ? "var(--warning)" : undefined }, failed: { text: "En panne", tint: "var(--danger)" }, changing: { text: "Change d’état", tint: "var(--warning)" },
}[service.state]);
/** What is broken first, then what should run, then what does, then the rest. */
export function byConcern(services: Service[], count: number): Service[] {
  const concern = (service: Service) => (service.state === "failed" ? 0 : isMissing(service) && !isNeedless(service, count) ? 1 : isRunning(service) || service.state === "changing" ? 2 : 3), rank = ({ id }: Service) => { const at = known.findIndex(([name]) => name === id); return at < 0 ? known.length : at; };
  return services.toSorted((a, b) => concern(a) - concern(b) || rank(a) - rank(b) || (a.id < b.id ? -1 : 1));
}
export function systemState(services: Service[], count: number): { text: string; tint: string } {
  const failed = services.filter(({ state }) => state === "failed").length, missing = services.filter(service => isMissing(service) && !isNeedless(service, count)).length;
  if (failed) return { text: failed === 1 ? "1 service en panne" : `${failed} services en panne`, tint: "var(--danger)" };
  return missing ? { text: missing === 1 ? "1 service à l’arrêt" : `${missing} services à l’arrêt`, tint: "var(--warning)" } : { text: "Tout tourne", tint: "var(--good)" };
}

const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"], frenchMonths = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"];
/** `Dec 27` → `27 décembre` */
export function journalDay({ day }: JournalLine): string {
  const [month = "", number = ""] = day.split(/\s+/), at = months.indexOf(month);
  return at < 0 ? day : `${Number(number) === 1 ? "1er" : Number(number)} ${frenchMonths[at]}`;
}
/** Nobody says how grave a line is before version 9.2: its words do. */
export function toneOf({ message }: JournalLine): string | undefined {
  if (/\b(no|0|without) (error|failure|warning)s?\b/i.test(message)) return undefined;
  if (/\b(error|failed|failure|fatal|panic|critical|segfault|out of memory)\b/i.test(message)) return "var(--danger)";
  return /\b(warn|warning|denied|refused|timeout|timed out|unable|cannot|invalid)\b/i.test(message) ? "var(--warning)" : undefined;
}
/** As it was written, or nearly. */
export const plainLine = ({ day, time, program, message }: JournalLine): string => [day, time, program && `${program}:`, message].filter(Boolean).join(" ");

/** What is wrong with a hosts file. @property faults Proxmox would not take it @property danger it would, and would not start any more */
export function hostsCheck(written: string, host: string): { faults: string[]; danger: string | undefined } {
  const own = addressInHosts(written, host), loss = "au prochain démarrage, Proxmox ne se lancerait plus et vous perdriez la main sur le serveur.";
  return {
    faults: faultsInHosts(written).map(({ line, is, word }) => `Ligne ${line}\u00A0: ${is === "nameless" ? "il manque le nom" : `« ${word} » n’est pas ${is === "notAName" ? "un nom" : "une adresse"}`}`),
    danger: !own ? `${host} n’a plus d’adresse\u00A0: ${loss}` : own.startsWith("127.") || own === "::1" ? `${host} doit avoir son adresse sur le réseau, pas ${own}\u00A0: ${loss}` : undefined,
  };
}

/** Against this computer. */
export const clockDifference = ({ lead }: HostClock): string => (Math.abs(lead) < 2 ? "Aucun" : `${coarse(Math.abs(lead))} ${lead > 0 ? "d’avance" : "de retard"}`);
export const clockTint = (clock: HostClock): string => (isOff(clock) ? "var(--warning)" : "var(--good)");
/** `America/Argentina/Buenos_Aires` as people say it. */
export const cityOf = (zone: string): string => (zone.split("/").at(-1) ?? zone).replaceAll("_", " ");
const nameOfZone = (zone: string, timeZoneName: "shortOffset" | "longGeneric") => { try { return new Intl.DateTimeFormat("fr-FR", { timeZone: zone, timeZoneName }).formatToParts().find(({ type }) => type === "timeZoneName")?.value ?? ""; } catch { return ""; } };
/** `UTC+1` at this moment. */
export const offsetOf = (zone: string): string => nameOfZone(zone, "shortOffset").replace("GMT", "UTC");
export const ownZone = (): string => Intl.DateTimeFormat().resolvedOptions().timeZone;
const plain = (text: string) => text.normalize("NFD").replace(/\p{M}/gu, "").replaceAll("_", " ").toLowerCase();
let spokenZones: Map<string, string> | undefined;
/** Those a search finds, by city or by region. This computer and the host come first. */
export function zonesMatching(text: string, before: string[]): string[] {
  const first = [...before, ownZone(), "UTC"].filter(Boolean), query = plain(text.trim());
  if (!query) return [...new Set(first)];
  spokenZones ??= new Map(Intl.supportedValuesOf("timeZone").map(zone => [zone, plain(`${zone} ${nameOfZone(zone, "longGeneric")}`)]));
  return [...new Set([...first, ...spokenZones.keys()])].filter(zone => (spokenZones!.get(zone) ?? plain(zone)).includes(query));
}

export const subscriptionWords: Record<Subscription["state"], { text: string; tint: string }> = {
  active: { text: "Actif", tint: "var(--good)" }, notfound: { text: "Aucun", tint: "var(--muted)" }, new: { text: "Pas encore vérifié", tint: "var(--warning)" }, expired: { text: "Terminé", tint: "var(--danger)" }, suspended: { text: "Suspendu", tint: "var(--danger)" }, invalid: { text: "Refusé", tint: "var(--danger)" },
};

// The options of the whole server

export const languages = [
  ["", "Celle du navigateur"], ["fr", "Français"], ["de", "Allemand"], ["en", "Anglais"], ["ar", "Arabe"], ["eu", "Basque"], ["ca", "Catalan"], ["zh_CN", "Chinois simplifié"], ["zh_TW", "Chinois traditionnel"], ["kr", "Coréen"], ["hr", "Croate"], ["da", "Danois"], ["es", "Espagnol"], ["ka", "Géorgien"], ["he", "Hébreu"], ["it", "Italien"],
  ["ja", "Japonais"], ["nl", "Néerlandais"], ["nb", "Norvégien bokmål"], ["nn", "Norvégien nynorsk"], ["fa", "Persan"], ["pl", "Polonais"], ["pt_BR", "Portugais du Brésil"], ["ru", "Russe"], ["sl", "Slovène"], ["sv", "Suédois"], ["tr", "Turc"], ["ukr", "Ukrainien"],
].map(([value, title]) => ({ value: value!, title: title! }));
export const webConsoles = [{ value: "", title: "La plus adaptée" }, { value: "html5", title: "noVNC" }, { value: "xtermjs", title: "xterm.js" }, { value: "vv", title: "SPICE" }];
export const workWords: Record<LimitedWork, string> = { clone: "Clonage", move: "Déplacement de disque", restore: "Restauration", migration: "Migration", default: "Le reste" };
export const policyWords: Record<(typeof shutdownPolicies)[number], string> = { conditional: "Selon qu’il s’arrête ou redémarre", freeze: "L’attendent", failover: "Repartent ailleurs, après une minute", migrate: "Déménagent avant" };
export const shapeWords: Record<TagShape, string> = { circle: "Pastille", dense: "Trait", full: "Nom entier", none: "Cachées" };
export const freedomWords: Record<(typeof tagFreedoms)[number], string> = { free: "Toutes", existing: "Celles qui existent", list: "Celles d’une liste", none: "Aucune" };
/** What security keys know this server as in a browser. */
export const securityKeyParts = [["rp", "Clés de sécurité, nom", "Mon Proxmox"], ["id", "Leur domaine", "pve.example.org"], ["origin", "Leur adresse", "https://pve.example.org:8006"]] as const;
/** « Restauration 100 Mo/s » */
export const limitWords = (options: ServerOptions): string[] => limitedWorks.flatMap(work => { const limit = limitOf(options, work); return limit === null ? [] : [`${workWords[work]} ${amount(limit * 1024)}/s`]; });
/** Those that new machines are offered: « De 200 à 299 ». */
export const numberWords = (options: ServerOptions): string => { const { first, last } = numbersOf(options); return last === null ? `À partir de ${first ?? 100}` : `De ${first ?? 100} à ${last}`; };
/** Black or white, whichever is easier to read, unless one was chosen. */
export function inkOf({ ground, ink }: TagColor): string {
  const value = Number.parseInt(ground, 16), [red, green, blue] = [value >> 16, value >> 8, value].map(part => part & 0xff);
  return ink ? `#${ink}` : red! * 0.299 + green! * 0.587 + blue! * 0.114 > 150 ? "#000" : "#fff";
}

// What is typed, looked at before Proxmox sees it. Nothing typed is not wrong.

export const mailFlaw = (text: string): string | undefined => (!text || /^[^\s@]+@[^\s@]+$/.test(text) ? undefined : "Une adresse complète, comme moi@example.org");
export const proxyFlaw = (text: string): string | undefined => (!text || /^https?:\/\/[^\s/]+\/?$/.test(text) ? undefined : "Une adresse complète, comme http://proxy.lan:3128");
export const nameServerFlaw = (text: string): string | undefined => hostFlaw(text.includes(":") ? 6 : 4, text);
export const domainFlaw = (text: string): string | undefined => (!text || isHostName(text) ? undefined : "Lettres, chiffres, tirets et points");
/** `10.0.0.0/24`: a whole network, so its own address is the right one. */
export const networkFlaw = (text: string): string | undefined => {
  const [host = "", size] = text.split("/"), isSix = text.includes(":");
  return !text || (!hostFlaw(isSix ? 6 : 4, host) && /^\d+$/.test(size ?? "") && Number(size) >= 8 && Number(size) <= (isSix ? 128 : 32)) ? undefined : hostFlaw(isSix ? 6 : 4, host) ? "Une adresse et sa taille, comme 10.0.0.0/24" : "Il manque la taille, comme /24";
};
/** What the addresses of network cards start with: one to three pairs, of which the first says that it is for one card. */
export const cardPrefixFlaw = (text: string): string | undefined => (!text ? undefined : !/^[0-9a-f]{2}(:[0-9a-f]{2}){0,2}$/i.test(text) ? "Une à trois paires, comme BC:24:11" : Number.parseInt(text.slice(0, 2), 16) % 2 ? "Le deuxième caractère doit être 0, 2, 4, 6, 8, A, C ou E" : undefined);
export const keyFlaw = (key: string): string | undefined => (!key || /^pve[1248][cbsp]-[0-9a-f]{10}$/.test(key) ? undefined : /^p(v(e([1248]([cbsp](-[0-9a-f]{0,9})?)?)?)?)?$/.test(key) ? "Elle a seize caractères" : "Une clé de Proxmox VE ressemble à pve1c-0123456789");
