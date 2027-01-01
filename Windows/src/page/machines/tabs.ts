import { Archive, Camera, Cpu, LayoutGrid, List, type LucideIcon, Shield, SlidersHorizontal, SquarePen, SquareTerminal, Users } from "lucide-react";
import type { Machine } from "../proxmox/cluster.ts";
import { isAmongOptions } from "./options/entries.ts";

export const machineTabs = ["summary", "console", "hardware", "options", "snapshots", "backups", "firewall", "access", "tasks"] as const;
export type MachineTab = (typeof machineTabs)[number];

/** A machine that is not there yet has nothing to sum up: what it is made of takes that place. */
export const planTabs = ["summary", "hardware", "options"] as const satisfies MachineTab[];

export const tabWords: Record<MachineTab, { title: string; icon: LucideIcon }> = {
  summary: { title: "Résumé", icon: LayoutGrid }, console: { title: "Console", icon: SquareTerminal }, hardware: { title: "Matériel", icon: Cpu }, options: { title: "Options", icon: SlidersHorizontal },
  snapshots: { title: "Instantanés", icon: Camera }, backups: { title: "Sauvegardes", icon: Archive }, firewall: { title: "Pare-feu", icon: Shield }, access: { title: "Accès", icon: Users }, tasks: { title: "Tâches", icon: List },
};
export const essentials = { title: "Essentiel", icon: SquarePen };

/** Where an option is set. All that is neither a note nor on the page of the options is hardware. */
export const sectionOf = (option: string, kind: Machine["kind"]): MachineTab => (option === "description" || option === "tags" ? "summary" : isAmongOptions(option, kind) ? "options" : "hardware");
