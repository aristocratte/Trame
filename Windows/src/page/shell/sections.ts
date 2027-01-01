import { Bell, CalendarClock, CircleArrowDown, HardDrive, type LucideIcon, Network, Settings, Shield, SquareTerminal, Users } from "lucide-react";
import type { Section } from "./place.ts";

export const sectionWords: Record<Section, { title: string; icon: LucideIcon }> = {
  console: { title: "Console", icon: SquareTerminal },
  network: { title: "Réseau", icon: Network },
  disks: { title: "Disques", icon: HardDrive },
  backups: { title: "Sauvegardes", icon: CalendarClock },
  firewall: { title: "Pare-feu", icon: Shield },
  accounts: { title: "Comptes", icon: Users },
  notifications: { title: "Notifications", icon: Bell },
  updates: { title: "Mises à jour", icon: CircleArrowDown },
  system: { title: "Système", icon: Settings },
};
