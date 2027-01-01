import { Bell, CalendarClock, CircleArrowDown, HardDrive, type LucideIcon, Network, Settings, Shield, SquareTerminal, Users } from "lucide-react";
import type { Section } from "./place.ts";

/** @property otherNames what people call it otherwise @property keywords for the search: what is set there, in the words of Proxmox and of who looks for it */
export const sectionWords: Record<Section, { title: string; icon: LucideIcon; otherNames: string[]; keywords: string }> = {
  console: { title: "Console", icon: SquareTerminal, otherNames: ["shell", "terminal du serveur"], keywords: "ssh root hôte node xterm ligne de commande" },
  network: { title: "Réseau", icon: Network, otherNames: ["network", "interfaces"], keywords: "vmbr0 bridge pont bond agrégat vlan ip adresse passerelle gateway mtu" },
  disks: { title: "Disques", icon: HardDrive, otherNames: ["disks", "disques physiques"], keywords: "smart santé zfs lvm thin directory partition gpt effacer wipe ssd usure" },
  backups: { title: "Sauvegardes", icon: CalendarClock, otherNames: ["sauvegardes planifiées", "backup"], keywords: "vzdump planning horaire rétention jobs automatique" },
  firewall: { title: "Pare-feu", icon: Shield, otherNames: ["firewall"], keywords: "datacenter règles groupes de sécurité alias ipset journal" },
  accounts: { title: "Comptes", icon: Users, otherNames: ["utilisateurs", "permissions"], keywords: "users groups roles rôles jetons token api acl realms domaines tfa totp mot de passe pool" },
  notifications: { title: "Notifications", icon: Bell, otherNames: ["alertes"], keywords: "mail smtp gotify webhook ntfy discord slack telegram téléphone sendmail matcher cible influxdb graphite métriques" },
  updates: { title: "Mises à jour", icon: CircleArrowDown, otherNames: ["updates", "apt"], keywords: "paquets upgrade dépôts repositories no-subscription version" },
  system: { title: "Système", icon: Settings, otherNames: ["réglages du serveur"], keywords: "dns hosts heure fuseau services certificat acme journal syslog abonnement" },
};
