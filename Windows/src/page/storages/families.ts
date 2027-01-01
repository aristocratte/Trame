import { Archive, Box, Disc, File, HardDrive, type LucideIcon, Scroll } from "lucide-react";
import type { Storage } from "../proxmox/cluster.ts";
import type { Volume } from "../proxmox/volumes.ts";

/** What a storage can hold, as people sort it. The disks of both kinds of machines read as one family. */
export type Family = { id: string; title: string; icon: LucideIcon };
const known: (Family & { contents: string[] })[] = [
  { id: "disks", title: "Disques", icon: HardDrive, contents: ["images", "rootdir"] }, { id: "backups", title: "Sauvegardes", icon: Archive, contents: ["backup"] }, { id: "installers", title: "Installeurs", icon: Disc, contents: ["iso"] },
  { id: "templates", title: "Modèles", icon: Box, contents: ["vztmpl"] }, { id: "scripts", title: "Scripts", icon: Scroll, contents: ["snippets"] }, { id: "imports", title: "Imports", icon: File, contents: ["import"] },
];
export const familyOf = (content: string): Family => known.find(({ contents }) => contents.includes(content)) ?? { id: content, title: content, icon: File };
/** Those a storage takes, and those it holds although it does not take them any more. */
export function familiesOf({ accepts }: Storage, volumes: Volume[]): Family[] {
  const found = [...accepts, ...volumes.map(({ content }) => content)].map(familyOf), rank = ({ id }: Family) => known.findIndex(family => family.id === id) + 1 || known.length + 1;
  return found.filter(({ id }, index) => found.findIndex(family => family.id === id) === index).sort((a, b) => rank(a) - rank(b) || a.title.localeCompare(b.title, "fr"));
}
