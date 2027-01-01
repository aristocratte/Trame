import type { MachineTab } from "../machines/tabs.ts";

/** The pages about the server itself, in the order of the sidebar. */
export const sections = ["console", "network", "disks", "backups", "firewall", "accounts", "notifications", "updates", "system"] as const;
export type Section = (typeof sections)[number];

/** What the page is about. */
export type Subject =
  | { is: "server" }
  /** @property setting the one the search leads to */
  | { is: "machine"; id: number; tab: MachineTab; task?: string; setting?: string }
  | { is: "newMachine"; tab: MachineTab; setting?: string }
  | { is: "storage"; id: string }
  | { is: "host"; section: Section }
  | { is: "tasks"; task?: string };

/** The same row of the sidebar. */
export const rowOf = (subject: Subject): string =>
  subject.is === "machine" ? `machine ${subject.id}` : subject.is === "storage" ? `storage ${subject.id}` : subject.is === "host" ? `host ${subject.section}` : subject.is;
