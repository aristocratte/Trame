import { board, cards, deviceKinds, display, drives, memory, processor } from "../machines/hardware/entries.ts";
import type { AnyOption } from "../machines/option.ts";
import { account, addressOf, behaviour, devices, inside, names, rights, startup, system } from "../machines/options/entries.ts";
import { summaryOptions } from "../machines/summary/NotesBlock.tsx";
import type { MachineTab } from "../machines/tabs.ts";

const disks = ["disque dur", "disques", "agrandir un disque", "ajouter un disque", "déplacer un disque", "taille du disque", "espace", "espace disque"], graphics = ["GPU", "carte graphique"];
/** What the owner of a homelab calls the things they look for most, when it is not what is written on the page. The rest is found by its title, its name in Proxmox and its keywords. */
const everyday = new Map(([
  [memory.size, ["RAM", "mémoire vive"]], [processor.cores, ["CPU", "processeur", "vCPU"]], [processor.limit, ["limiter le processeur", "limiter le CPU"]],
  [drives.disks, disks], [drives.volumes, [...disks, "partager un dossier", "monter un dossier"]], [drives.discs, ["ISO", "image ISO", "monter un ISO"]],
  [cards, ["réseau", "adresse", "IP", "adresse IP", "IP fixe", "MAC", "adresse MAC", "VLAN", "pont", "débit", "vitesse", "ajouter une carte réseau"]],
  [deviceKinds.usb.option, ["clé USB"]], [deviceKinds.pci.option, graphics], [deviceKinds.node.option, [...graphics, "clé USB"]], [deviceKinds.folder.option, ["partager un dossier"]],
  [display.display, ["écran", "console", "VNC"]], [board.firmware, ["BIOS", "UEFI"]], [startup.start, ["démarrage", "démarrage automatique", "lancer avec le serveur"]], [devices, ["disque de démarrage"]],
  [behaviour.protection, ["protéger", "protection"]], [system.name, ["renommer", "changer le nom"]], [inside.name, ["nom", "renommer", "changer le nom"]], [system.system, ["système", "OS"]], [addressOf("net0"), ["adresse", "IP", "adresse IP", "IP fixe"]],
  [names.servers, ["DNS"]], [inside.timezone, ["heure"]], [behaviour.clock, ["heure", "fuseau horaire"]], [account.keys, ["SSH"]], [rights.nesting, ["Docker"]], [summaryOptions[0], ["description", "commentaire"]], [summaryOptions[1], ["tags", "labels"]],
] as [AnyOption, string[]][]).map(([option, names]) => [option.setting.id, names] as const));
export const everydayNames = ({ setting }: AnyOption): readonly string[] => everyday.get(setting.id) ?? [];

export const tabNames: Record<MachineTab, { otherNames: string[]; keywords: string }> = {
  summary: { otherNames: ["graphiques", "consommation"], keywords: "summary état utilisation statistiques notes étiquettes" },
  console: { otherNames: ["terminal", "écran", "VNC", "shell", "ligne de commande", "prendre la main", "contrôle à distance"], keywords: "noVNC xterm SPICE bureau clavier souris connexion" },
  hardware: { otherNames: [], keywords: "hardware" }, options: { otherNames: [], keywords: "réglages paramètres" },
  snapshots: { otherNames: ["snapshots", "revenir en arrière", "restaurer un instantané", "supprimer un instantané"], keywords: "rollback point retour" },
  backups: { otherNames: ["backups", "restaurer", "restaurer une sauvegarde", "supprimer une sauvegarde"], keywords: "vzdump archive retour" },
  firewall: { otherNames: ["firewall", "port", "ouvrir un port", "bloquer un port", "fermer un port", "ajouter une règle"], keywords: "règles ports filtrer autoriser interdire ssh http https" },
  access: { otherNames: ["donner accès", "droits", "permissions", "utilisateurs"], keywords: "accès compte rôle acl" }, tasks: { otherNames: ["journal", "logs", "historique", "erreurs"], keywords: "tasks échecs" },
};
