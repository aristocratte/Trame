import { Archive, Boxes, Folder, FolderSync, HardDriveDownload, Hexagon, Layers, type LucideIcon, Network, ShieldCheck } from "lucide-react";
import type { Choice } from "../design/controls.tsx";

/** One thing to say about a storage. @property name as Proxmox calls it @property isFound the server can be asked what there is @property isFine rarely touched */
export type Question = { name: string; title: string; prompt?: string; isNeeded?: boolean; isFound?: boolean; isFine?: boolean };

const server: Question = { name: "server", title: "Serveur", prompt: "192.168.1.10", isNeeded: true }, path = (prompt: string): Question => ({ name: "path", title: "Chemin", prompt, isNeeded: true });
const disks: Choice[] = [{ value: "images", title: "Disques de VM" }, { value: "rootdir", title: "Conteneurs" }], backups: Choice = { value: "backup", title: "Sauvegardes" };
const files: Choice[] = [backups, { value: "iso", title: "Installeurs" }, { value: "vztmpl", title: "Modèles" }, { value: "snippets", title: "Scripts" }], everything = [...files, { value: "import", title: "Imports" }, ...disks];

/** @property contents what it can hold, the usual choice first @property usual what it holds unless told otherwise */
type Kind = { title: string; icon: LucideIcon; help: string; questions: Question[]; contents: Choice[]; usual: string[]; hasPassword?: boolean; /** It may be a folder that is already shared by other means. */ maybeShared?: boolean };
const usualFiles = ["backup", "iso", "vztmpl"], allDisks = ["images", "rootdir"];

/** The kinds of storages Proxmox knows, and what it takes to set one up. */
export const storageKinds = {
  dir: { title: "Dossier", icon: Folder, help: "Un dossier du serveur, ou un disque monté", questions: [path("/mnt/usb"), { name: "is_mountpoint", title: "Dossier où un disque est monté", prompt: "yes", isFine: true }], contents: everything, usual: usualFiles, maybeShared: true },
  nfs: { title: "NFS", icon: FolderSync, help: "Un partage d’un NAS ou d’un autre Linux", questions: [server, { name: "export", title: "Partage", prompt: "/volume1/proxmox", isNeeded: true, isFound: true }, { name: "options", title: "Options de montage", prompt: "vers=4.2", isFine: true }], contents: everything, usual: usualFiles },
  cifs: {
    title: "Partage Windows", icon: FolderSync, help: "SMB\u00A0: un partage de Windows, d’un NAS ou d’un Mac", hasPassword: true, contents: everything, usual: usualFiles,
    questions: [server, { name: "username", title: "Compte", prompt: "aris" }, { name: "share", title: "Partage", prompt: "proxmox", isNeeded: true, isFound: true }, { name: "domain", title: "Domaine", isFine: true }, { name: "subdir", title: "Sous-dossier", prompt: "/pve", isFine: true }, { name: "smbversion", title: "Version de SMB", prompt: "3.11", isFine: true }],
  },
  pbs: {
    title: "Backup Server", icon: Archive, help: "Proxmox Backup Server\u00A0: des sauvegardes qui ne gardent que ce qui change", hasPassword: true, contents: [backups], usual: ["backup"],
    questions: [server, { name: "username", title: "Compte", prompt: "sauvegarde@pbs", isNeeded: true }, { name: "fingerprint", title: "Empreinte du certificat", prompt: "AA:BB:…" }, { name: "datastore", title: "Datastore", prompt: "main", isNeeded: true, isFound: true }, { name: "namespace", title: "Espace de noms", isFine: true }, { name: "port", title: "Port", prompt: "8007", isFine: true }],
  },
  zfspool: { title: "ZFS", icon: ShieldCheck, help: "Un pool qui existe déjà sur le serveur", questions: [{ name: "pool", title: "Pool", prompt: "tank", isNeeded: true, isFound: true }, { name: "blocksize", title: "Taille des blocs", prompt: "16k", isFine: true }], contents: disks, usual: allDisks },
  lvmthin: { title: "LVM-thin", icon: Layers, help: "Des disques qui ne prennent que ce qui est écrit", questions: [{ name: "vgname", title: "Groupe de volumes", prompt: "pve", isNeeded: true }, { name: "thinpool", title: "Pool", prompt: "data", isNeeded: true, isFound: true }], contents: disks, usual: allDisks },
  lvm: { title: "LVM", icon: Boxes, help: "Un groupe de volumes qui existe déjà", questions: [{ name: "vgname", title: "Groupe de volumes", prompt: "vg0", isNeeded: true, isFound: true }], contents: disks, usual: allDisks, maybeShared: true },
  btrfs: { title: "BTRFS", icon: Folder, help: "Un dossier sur un système de fichiers BTRFS", questions: [path("/mnt/btrfs")], contents: everything, usual: usualFiles, maybeShared: true },
  iscsi: { title: "iSCSI", icon: Network, help: "Un disque offert par un autre serveur", questions: [{ name: "portal", title: "Portail", prompt: "192.168.1.10", isNeeded: true }, { name: "target", title: "Cible", prompt: "iqn.2005-10.org.freenas:pve", isNeeded: true, isFound: true }], contents: disks.slice(0, 1), usual: [] },
  cephfs: { title: "CephFS", icon: Hexagon, help: "Un cluster Ceph", questions: [{ name: "monhost", title: "Moniteurs", prompt: "10.0.0.1 10.0.0.2" }, { name: "username", title: "Compte", prompt: "admin" }], contents: files, usual: usualFiles },
  rbd: { title: "Ceph RBD", icon: Hexagon, help: "Un cluster Ceph", questions: [{ name: "pool", title: "Pool", prompt: "rbd", isNeeded: true }, { name: "monhost", title: "Moniteurs", prompt: "10.0.0.1 10.0.0.2" }, { name: "username", title: "Compte", prompt: "admin" }], contents: disks, usual: allDisks },
} satisfies Record<string, Kind>;
export type StorageKind = keyof typeof storageKinds;
export const allKinds = Object.keys(storageKinds) as StorageKind[];
/** One that a later version adds is shown as a folder. */
export const kindOf = (name: string): Kind => (storageKinds as Record<string, Kind>)[name] ?? { ...storageKinds.dir, title: name, icon: HardDriveDownload, questions: [] };

/** What it takes to ask the server what there is, by the names it goes by in the question. Nothing as long as something is missing. */
export function queryFor(kind: string, options: Record<string, string>, password: string): Record<string, string> | undefined {
  const given = (names: Record<string, string | undefined>) => Object.fromEntries(Object.entries(names).filter((entry): entry is [string, string] => !!entry[1]));
  switch (kind) {
    case "nfs": return options.server ? { server: options.server } : undefined;
    case "iscsi": return options.portal ? { portal: options.portal } : undefined;
    case "cifs": case "pbs": return !options.server || (kind === "pbs" && !password) ? undefined : given({ server: options.server, username: options.username, password, fingerprint: options.fingerprint, domain: options.domain });
    case "lvmthin": return options.vgname ? { vg: options.vgname } : undefined;
    case "lvm": case "zfspool": return {};
    default: return undefined;
  }
}
