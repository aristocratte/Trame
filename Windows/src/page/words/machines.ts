import { Box, type LucideIcon, Monitor } from "lucide-react";
import { type Cluster, isStarting, type Machine } from "../proxmox/cluster.ts";

/** `VM 110`, `CT 109`: how Proxmox and its command line call it. */
export const reference = ({ kind, id }: Machine): string => `${kind === "virtualMachine" ? "VM" : "CT"} ${id}`;
export const machineIcon = ({ kind }: Machine): LucideIcon => (kind === "virtualMachine" ? Monitor : Box);

/** Proxmox holds a machine while it works on it, and keeps holding it when that failed. */
const locks: Record<string, string> = {
  backup: "Sauvegarde en cours", clone: "Clonage en cours", create: "Création en cours", destroyed: "Suppression en cours", disk: "Changement de disque en cours",
  migrate: "Migration en cours", rollback: "Retour à un instantané en cours", snapshot: "Instantané en cours", "snapshot-delete": "Instantané en cours",
  suspended: "En veille prolongée", suspending: "Mise en veille en cours",
};

/** How it is, in words and in colour. Without a tint, nothing is going on. */
export function standing({ state, lock, node }: Machine, cluster: Cluster): { text: string; tint: string | undefined } {
  if (lock) return { text: locks[lock] ?? `Verrouillée (${lock})`, tint: lock === "suspended" ? undefined : "var(--accent)" };
  switch (state.is) {
    case "running": return { text: "En marche", tint: "var(--good)" };
    case "paused": return { text: "En pause", tint: "var(--warning)" };
    case "stopped": return { text: "Éteinte", tint: undefined };
    case "template": return { text: "Modèle", tint: undefined };
    case "unknown": return { text: isStarting(cluster, node) ? "En attente" : "État inconnu", tint: undefined };
  }
}
