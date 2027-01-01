import { Activity, Clock, Database, Folder, Globe, LayoutGrid, Lock, type LucideIcon, Mail, Monitor, Printer, Radio, ShieldCheck, SquareTerminal, Users, Waypoints } from "lucide-react";
import { arePortsUsed, type Guess, guess } from "./address.ts";

type Kind = "remote" | "web" | "mail" | "files" | "database" | "network" | "tunnel" | "screen" | "printing" | "clock" | "watching" | "people" | "other";
const icons: Record<Kind, LucideIcon> = {
  remote: SquareTerminal, web: Globe, mail: Mail, files: Folder, database: Database, network: Waypoints, tunnel: ShieldCheck, screen: Monitor, printing: Printer, clock: Clock, watching: Activity, people: Users, other: LayoutGrid,
};

/** A ready-made service, as Proxmox calls it and as people do. @property name `SSH`: what goes in the rule, as its macro @property ports `TCP 22`, empty when only the server knows */
export type Service = { name: string; words: string; ports: string; kind: Kind };

/** Those Proxmox comes with. It describes them in English, and does not say their ports. */
const all: Service[] = ([
  ["SSH", "Connexion à distance", "TCP 22", "remote"],
  ["Telnet", "Terminal sans chiffrement", "TCP 23", "remote"],
  ["Telnets", "Terminal Telnet chiffré", "TCP 992", "remote"],
  ["HTTP", "Sites web", "TCP 80", "web"],
  ["HTTPS", "Sites web chiffrés", "TCP 443", "web"],
  ["HTTP/3", "Sites web en QUIC", "UDP 443", "web"],
  ["Web", "Sites web, chiffrés ou non", "TCP 80, 443", "web"],
  ["Webcache", "Proxy web", "TCP 8080", "web"],
  ["Squid", "Proxy web Squid", "TCP 3128", "web"],
  ["ICPV2", "Caches Squid entre eux", "UDP 3130", "web"],
  ["Webmin", "Administration Webmin", "TCP 10000", "web"],
  ["PMG", "Proxmox Mail Gateway", "TCP 8006", "web"],
  ["DNS", "Noms de domaine", "TCP, UDP 53", "network"],
  ["MDNS", "Noms sur le réseau local, Bonjour", "UDP 5353", "network"],
  ["Ping", "Savoir si la machine répond", "ICMP", "network"],
  ["Trcrt", "Traceroute", "UDP 33434 à 33524, ICMP", "network"],
  ["DHCPfwd", "Relais DHCP", "UDP 67, 68", "network"],
  ["DHCPv6", "Adresses IPv6 automatiques", "UDP 546, 547", "network"],
  ["NeighborDiscovery", "Découverte des voisins IPv6", "ICMPv6", "network"],
  ["BGP", "Routage BGP", "TCP 179", "network"],
  ["OSPF", "Routage OSPF", "OSPF", "network"],
  ["RIP", "Routage RIP", "UDP 520", "network"],
  ["RNDC", "Pilotage de BIND", "TCP 953", "network"],
  ["Whois", "À qui est un domaine", "TCP 43", "network"],
  ["Auth", "Identification identd", "TCP 113", "network"],
  ["OpenVPN", "VPN OpenVPN", "UDP 1194", "tunnel"],
  ["IPsec", "VPN IPsec", "UDP 500, ESP", "tunnel"],
  ["IPsecah", "VPN IPsec, en-tête AH", "UDP 500, AH", "tunnel"],
  ["IPsecnat", "VPN IPsec derrière un NAT", "UDP 500, 4500, ESP", "tunnel"],
  ["L2TP", "VPN L2TP", "UDP 1701", "tunnel"],
  ["PPtP", "VPN PPTP", "TCP 1723, GRE", "tunnel"],
  ["GRE", "Tunnels GRE", "GRE", "tunnel"],
  ["IPIP", "Tunnels IP dans IP", "IPIP", "tunnel"],
  ["SixXS", "Tunnels IPv6 SixXS", "", "tunnel"],
  ["SMB", "Partage de fichiers Windows", "TCP 139, 445", "files"],
  ["SMBswat", "Administration de Samba", "TCP 901", "files"],
  ["FTP", "Transfert de fichiers", "TCP 21", "files"],
  ["TFTP", "Transfert de fichiers au démarrage", "UDP 69", "files"],
  ["Rsync", "Synchronisation de fichiers", "TCP 873", "files"],
  ["Git", "Dépôts Git", "TCP 9418", "files"],
  ["SVN", "Dépôts Subversion", "TCP 3690", "files"],
  ["CVS", "Dépôts CVS", "TCP 2401", "files"],
  ["Ceph", "Stockage réparti Ceph", "TCP 3300, 6789, 6800 à 7300", "files"],
  ["PBS", "Proxmox Backup Server", "TCP 8007", "files"],
  ["Amanda", "Sauvegardes Amanda", "TCP, UDP 10080", "files"],
  ["BitTorrent", "BitTorrent 3.1 et avant", "TCP 6881 à 6889, UDP 6881", "files"],
  ["BitTorrent32", "BitTorrent 3.2 et après", "TCP 6881 à 6999, UDP 6881", "files"],
  ["GNUnet", "Échanges entre pairs GNUnet", "TCP, UDP 1080, 2086", "files"],
  ["DAAP", "Musique partagée par iTunes", "TCP, UDP 3689", "files"],
  ["MySQL", "Base MySQL ou MariaDB", "TCP 3306", "database"],
  ["PostgreSQL", "Base PostgreSQL", "TCP 5432", "database"],
  ["MSSQL", "Base Microsoft SQL Server", "TCP 1433", "database"],
  ["RDP", "Bureau à distance Windows", "TCP 3389", "screen"],
  ["VNC", "Écrans VNC", "TCP 5900 à 5999", "screen"],
  ["VNCL", "Visionneuse VNC en écoute", "TCP 5500", "screen"],
  ["SPICEproxy", "Écrans SPICE de Proxmox", "TCP 3128", "screen"],
  ["Citrix", "Bureau Citrix", "TCP 1494, 2598, UDP 1604", "screen"],
  ["PCA", "Symantec pcAnywhere", "TCP 5631, UDP 5632", "screen"],
  ["Mail", "Envoi du courrier, tous les ports", "TCP 25, 465, 587", "mail"],
  ["SMTP", "Courrier entre serveurs", "TCP 25", "mail"],
  ["SMTPS", "Envoi du courrier, chiffré", "TCP 465", "mail"],
  ["Submission", "Envoi du courrier par les personnes", "TCP 587", "mail"],
  ["IMAP", "Lecture du courrier", "TCP 143", "mail"],
  ["IMAPS", "Lecture du courrier, chiffrée", "TCP 993", "mail"],
  ["POP3", "Relève du courrier", "TCP 110", "mail"],
  ["POP3S", "Relève du courrier, chiffrée", "TCP 995", "mail"],
  ["SPAMD", "Antispam SpamAssassin", "TCP 783", "mail"],
  ["Razor", "Antispam Razor", "TCP 2703", "mail"],
  ["DCC", "Antispam DCC", "TCP 6277", "mail"],
  ["LDAP", "Annuaire", "TCP 389", "people"],
  ["LDAPS", "Annuaire chiffré", "TCP 636", "people"],
  ["Finger", "Annuaire Finger", "TCP 79", "people"],
  ["HKP", "Serveur de clés OpenPGP", "TCP 11371", "people"],
  ["IRC", "Discussions IRC", "TCP 6667", "people"],
  ["ICQ", "Messagerie ICQ", "TCP 5190", "people"],
  ["MSNP", "Messagerie Microsoft", "TCP 1863", "people"],
  ["NNTP", "Forums Usenet", "TCP 119", "people"],
  ["NNTPS", "Forums Usenet, chiffrés", "TCP 563", "people"],
  ["NTP", "Mise à l’heure", "UDP 123", "clock"],
  ["Time", "Heure, RFC 868", "TCP 37", "clock"],
  ["Rdate", "Heure à distance, rdate", "TCP 37", "clock"],
  ["Syslog", "Journaux envoyés par d’autres", "TCP, UDP 514", "watching"],
  ["SNMP", "Surveillance SNMP", "UDP 161, 162, TCP 161", "watching"],
  ["Munin", "Surveillance Munin", "TCP 4949", "watching"],
  ["Printer", "Impression LPD", "TCP 515", "printing"],
  ["Jetdirect", "Imprimantes HP Jetdirect", "TCP 9100", "printing"],
  ["SANE", "Scanners en réseau", "TCP 6566", "printing"],
  ["Distcc", "Compilation répartie", "TCP 3632", "other"],
] as [string, string, string, Kind][]).map(([name, words, ports, kind]) => ({ name, words, ports, kind }));
const known = new Map(all.map(service => [service.name, service]));

export const serviceNamed = (name: string): Service => known.get(name) ?? { name, words: "", ports: "", kind: "other" };
/** What most machines need, first. */
export const usualServices = ["SSH", "HTTP", "HTTPS", "Ping", "DNS"].map(serviceNamed);
/** All the server has, with our words when we have some and its own otherwise. */
export const servicesOf = (macros: { name: string; summary: string }[]): Service[] => macros.map(({ name, summary }) => known.get(name) ?? { name, words: summary, ports: "", kind: "other" });

export const serviceIcon = ({ name, kind }: Service): LucideIcon => (name === "HTTPS" ? Lock : name === "Ping" ? Radio : icons[kind]);
/** In a sentence: « Accepter le ping ». */
export const spokenService = ({ name }: Service): string => ({ Ping: "le ping", Web: "HTTP et HTTPS", Mail: "le courrier" })[name] ?? name;
/** How people get into a machine from afar. */
export const doorTo = (system: string): Service => serviceNamed(/^(win|w2k|wxp|wvista)/.test(system) ? "RDP" : "SSH");

/** Whether it uses this port, read in `ports`: `TCP 3300, 6789, 6800 à 7300`, `TCP, UDP 53`, `UDP 500, ESP`. */
export function serviceCovers({ ports }: Service, transport: string, port: number | undefined): Guess {
  if (!ports) return guess.unsure;
  let speaking: string[] = [];
  let hasPorts = false;
  for (const part of ports.split(", ")) {
    const [name] = part.match(/^[A-Za-z]\w*/) ?? [], numbers = (part.slice(name?.length ?? 0).match(/\d+/g) ?? []).map(Number);
    if (name) {
      // `TCP, UDP 53`: both speak of what follows. `UDP 500, ESP`: the first is over.
      if (hasPorts) {
        speaking = [];
        hasPorts = false;
      }
      speaking.push(name.toLowerCase());
    }
    const [first] = numbers, last = numbers.at(-1);
    if (first === undefined || last === undefined) {
      if (speaking.includes(transport) && !arePortsUsed(transport)) return guess.yes;
      continue;
    }
    hasPorts = true;
    if (port !== undefined && speaking.includes(transport) && first <= port && port <= last) return guess.yes;
  }
  return guess.no;
}
/** Whose only port this is: 22 is SSH. Beside HTTP and HTTPS, a port of the web is anybody’s: 8080 has no name. */
export const serviceOn = (transport: string, port: number | undefined): Service | undefined =>
  port === undefined ? undefined : all.find(service => service.ports === `${transport.toUpperCase()} ${port}` && (service.kind !== "web" || usualServices.includes(service)));

const plain = (text: string) => text.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();
/** By name, by what it is for or by port, those whose name starts with what is typed first. */
export function matchingServices(services: Service[], typed: string): Service[] {
  const query = plain(typed.trim());
  const rank = ({ name, words, ports }: Service) => (plain(name).startsWith(query) ? 0 : ports.split(/\D+/).includes(query) ? 1 : plain(`${name} ${words}`).includes(query) ? 2 : 3);
  return services.filter(service => rank(service) < 3).sort((a, b) => rank(a) - rank(b));
}
