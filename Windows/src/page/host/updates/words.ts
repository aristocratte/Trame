import {
  Archive, ArrowDownToLine, ArrowLeftRight, BadgeCheck, Book, Box, ClipboardClock, Clock, CodeXml, Cpu, FileKey, Group, HardDrive, Heart, Key, Languages, Library, Lock, type LucideIcon, Monitor, Network, Package, Power, Server, Settings, Shield, SquareTerminal, UserKey, Users, Waypoints, Wrench,
} from "lucide-react";
import { type Changelog, type Family, flawsIn, installedOf, isCeph, isKernel, needsSubscription, type Offer, type Software, type Source, type Sources, bringsProxmox, waitingKernel } from "../../proxmox/updates.ts";
import { compareVersions, shortVersion } from "../../proxmox/debian.ts";

/** What a package is called by people. What is reached from outside or keeps secrets comes first, then what the server is made of. A name that ends with a dash is that of every version of the same thing. */
const known: [name: string, title: string, icon: LucideIcon][] = [
  ["proxmox-kernel-", "Noyau Linux", Cpu], ["pve-kernel-", "Noyau Linux", Cpu], ["openssh-server", "SSH", SquareTerminal], ["libssl3", "OpenSSL", Lock], ["libssl3t64", "OpenSSL", Lock], ["pve-manager", "Proxmox VE", Server], ["pve-qemu-kvm", "QEMU, pour les VM", Monitor], ["lxc-pve", "LXC, pour les conteneurs", Box],
  ["libpve-access-control", "Comptes de Proxmox", Users], ["tailscale", "Tailscale", Network], ["cloudflared", "Tunnel Cloudflare", Network], ["libc6", "Bibliothèque C", Library], ["libgnutls30", "GnuTLS", Lock], ["libgnutls30t64", "GnuTLS", Lock], ["systemd", "systemd", Settings], ["sudo", "sudo", UserKey],
  ["libpam-modules", "Ouverture de session", UserKey], ["login", "Comptes Linux", UserKey], ["bind9-host", "Outils DNS", Network], ["libkrb5-3", "Kerberos", Lock], ["smbclient", "Samba", HardDrive], ["libssh2-1", "libssh2", Lock], ["xz-utils", "XZ", Archive], ["libexpat1", "Expat", CodeXml],
  ["libxml2", "libxml2", CodeXml], ["perl", "Perl", CodeXml], ["python3.11", "Python", CodeXml], ["python3.13", "Python", CodeXml], ["rsync", "rsync", ArrowLeftRight], ["wget", "wget", ArrowDownToLine], ["gpg", "GnuPG", Lock], ["grub-efi-amd64", "GRUB, au démarrage", Power], ["shim-signed", "Démarrage sécurisé", Power],
  ["intel-microcode", "Microcode du processeur", Cpu], ["amd64-microcode", "Microcode du processeur", Cpu], ["pve-firmware", "Microprogrammes du matériel", Cpu], ["zfsutils-linux", "ZFS", HardDrive], ["corosync", "Corosync, entre serveurs", Waypoints], ["proxmox-firewall", "Pare-feu de Proxmox", Shield],
  ["libpve-network-perl", "Réseaux virtuels de Proxmox", Network], ["pve-ha-manager", "Haute disponibilité", Heart], ["proxmox-backup-client", "Proxmox Backup", Archive], ["nfs-common", "NFS", HardDrive], ["chrony", "Mise à l’heure", Clock], ["ca-certificates", "Autorités de certification", BadgeCheck],
  ["apt", "APT", Package], ["util-linux", "Outils de base", Wrench], ["e2fsprogs", "Outils ext4", HardDrive], ["tzdata", "Fuseaux horaires", ClipboardClock], ["proxmox-archive-keyring", "Clés des sources de Proxmox", Key], ["debian-archive-keyring", "Clés des sources de Debian", FileKey],
  ["pve-docs", "Documentation de Proxmox", Book], ["pve-i18n", "Traductions de Proxmox", Languages],
];
/** @property rank the lower, the sooner it deserves a look. What nobody has heard of comes last */
export function familyWords(family: Family): { title: string; icon: LucideIcon; rank: number } {
  const rank = known.findIndex(([name]) => family.some(own => (name.endsWith("-") ? isKernel(own) && own.name.startsWith(name) : own.name === name))), [, title = family[0].name, icon = Package] = known[rank] ?? [];
  return { title, icon, rank: rank < 0 ? known.length : rank };
}
/** What matters most first. */
export const byImportance = (families: Family[]): Family[] => families.toSorted((a, b) => familyWords(a).rank - familyWords(b).rank || (a[0].name < b[0].name ? -1 : 1));
/** What it is for whoever knows Linux. */
export const familyDetail = (family: Family): string => (family.length === 1 && familyWords(family).title === family[0].name ? family[0].summary : family.map(({ name }) => name).join(", "));
/** `1.10.0-3+b1 → 1.10.0-3+deb12u1` */
export const stepOf = (family: Family): string => { const installed = installedOf(family), next = shortVersion(family[0].available); return installed ? `${shortVersion(installed)} → ${next}` : `Nouveau\u2003${next}`; };
export const matches = (family: Family, text: string): boolean => { const query = text.trim().toLowerCase(); return !query || familyWords(family).title.toLowerCase().includes(query) || family.some(({ name, summary }) => `${name} ${summary}`.toLowerCase().includes(query)); };

/** Whether the host has to start again before it runs what it has. `later`: once this kernel is installed. `awaited`: it is there, and another one runs. */
export type Restart = { is: "needless" } | { is: "later" | "awaited"; kernel: string };
export function restartFor(families: Family[], software: Software | undefined): Restart {
  const waiting = software && waitingKernel(software), [newest] = families.filter(family => family.some(isKernel)).map(([{ available }]) => available).sort((a, b) => compareVersions(b, a));
  return waiting ? { is: "awaited", kernel: waiting.replace(/-pve$/, "") } : newest ? { is: "later", kernel: shortVersion(newest) } : { is: "needless" };
}
/** Which of them are wanted. */
export type Subject = "all" | "flaws" | "restart";
export const flawsOf = (changelog: Changelog | undefined): string[] => (changelog ? flawsIn(changelog) : []);

/** What Proxmox would call it, when it is one of its own: `no-subscription`, `ceph-squid-enterprise`. */
function handleOf({ components: [kind = ""], addresses: [address = ""] }: Source): string | undefined {
  const ceph = address.match(/ceph-([a-z]+)/)?.[1], own: Record<string, string> = { "pve-enterprise": "enterprise", "pve-no-subscription": "no-subscription", pvetest: "test", "pve-test": "test" };
  return own[kind] ?? (ceph && ["enterprise", "no-subscription", "test"].includes(kind) ? `ceph-${ceph}-${kind}` : undefined);
}
export function offerTitle({ handle }: Pick<Offer, "handle">): string {
  const kind = handle.endsWith("no-subscription") ? "sans abonnement" : handle.endsWith("enterprise") ? "avec abonnement" : "versions d’essai", release = handle.split("-")[1] ?? "";
  return `${isCeph({ handle, isOn: undefined }) ? `Ceph ${release.charAt(0).toUpperCase()}${release.slice(1)}` : "Proxmox VE"}, ${kind}`;
}
/** What it brings, and from whom. */
export function sourceTitle(source: Source): string {
  const handle = handleOf(source), { origin, suites: [suite = ""], addresses: [address = ""], file } = source;
  if (handle) return offerTitle({ handle });
  if (origin?.startsWith("Debian")) return suite.includes("security") ? "Debian, sécurité" : suite.endsWith("-updates") ? "Debian, corrections" : suite.endsWith("-backports") ? "Debian, versions plus récentes" : "Debian";
  // `https://pkgs.tailscale.com/stable/debian` → `tailscale.com`
  return origin ?? ((URL.parse(address)?.hostname || address || file).replace(/^(www|pkgs?|apt|packages|download|repo|deb)\./, ""));
}
export const sourceDetail = ({ addresses, suites, components }: Source): string => [addresses, suites, components].map(words => words.join(" ")).filter(Boolean).join("\u2003");
/** What Proxmox finds wrong with a source, in French as far as it is known. */
function inFrench(remark: string): string {
  const old = remark.match(/old suite '(.+)' configured/)?.[1], wrong = remark.match(/suite '(.+)' should not be used in production/)?.[1];
  return old ? `${old} est une ancienne version de Debian` : wrong ? `${wrong} n’est pas la version de Debian de ce serveur` : remark.includes("name of the stable distribution") ? "Le nom de la version serait plus sûr que « stable », qui changera de lui-même" : remark;
}
/** What is wrong with it as it is used. */
export const sourceWarnings = (source: Source): string[] => (source.isOn ? [...source.remarks.map(inFrench), ...(/(^|-)test$/.test(handleOf(source) ?? "") ? ["Des versions qui n’ont pas fini d’être essayées"] : [])] : []);

/** What keeps a host from getting the updates of Proxmox. @param hasSubscription nothing when nobody knows: nothing is said then */
export const troubleIn = (sources: Sources, hasSubscription: boolean | undefined): "subscriptionMissing" | "noProxmox" | undefined => (hasSubscription === false && sources.sources.some(source => source.isOn && needsSubscription(source)) ? "subscriptionMissing" : bringsProxmox(sources) ? undefined : "noProxmox");

/** What apt says went wrong while it was asking the sources: `Err:5 https://enterprise.proxmox.com/debian/pve bookworm InRelease`, and what is wrong with it on the next line. Otherwise `E: Failed to fetch …`. */
export function searchFailure(log: string[]): string | undefined {
  for (const [index, line] of log.entries()) {
    const address = line.match(/^Err:\d+ (\S+)/)?.[1];
    if (address && log[index + 1]) return `${URL.parse(address)?.hostname || address}\u00A0: ${log[index + 1]!.trim().replace(/\s*\[IP.*$/, "")}`;
  }
  return log.find(line => line.startsWith("E: "))?.slice(3);
}
/** Those people ask for first. */
export const mainComponents: [name: string, title: string, icon: LucideIcon][] = [["pve-manager", "Proxmox VE", Server], ["pve-qemu-kvm", "QEMU", Monitor], ["lxc-pve", "LXC", Box], ["zfsutils-linux", "ZFS", HardDrive], ["ceph", "Ceph", Group]];
