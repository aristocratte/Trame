import { loadOf, type Machine } from "../proxmox/cluster.ts";

export type Column = "reference" | "state" | "processor" | "memory" | "disk" | "address";

const words = new Intl.Collator("fr", { numeric: true }).compare;

/** Those with nothing to compare come last, whichever way. */
export function sorted(machines: Machine[], column: Column, way: "up" | "down", addresses: Record<number, string[]>): Machine[] {
  const value = (machine: Machine): number | string | undefined => {
    switch (column) {
      case "reference": return machine.id;
      case "state": return loadOf(machine) ? 0 : 1;
      case "processor": return loadOf(machine)?.processor;
      case "memory": return loadOf(machine)?.memory;
      case "disk": return machine.limits.disk;
      case "address": return addresses[machine.id]?.[0];
    }
  };
  return [...machines].sort((first, second) => {
    const a = value(first), b = value(second);
    if (a === undefined || b === undefined) return Number(a === undefined) - Number(b === undefined) || first.id - second.id;
    const order = typeof a === "number" && typeof b === "number" ? a - b : words(String(a), String(b));
    return (way === "up" ? order : -order) || first.id - second.id;
  });
}
