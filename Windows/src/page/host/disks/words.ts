import { amount } from "../../design/format.ts";
import type { DiskPool, Fact, Health, HostDisk } from "../../proxmox/hostDisks.ts";

const natures: Record<HostDisk["kind"], string> = { nvme: "NVMe", ssd: "SSD", hdd: "disque dur", usb: "USB", unknown: "" };
/** `256 Go NVMe` */
export const natureOf = ({ kind, size }: HostDisk): string => `${amount(size)} ${natures[kind]}`.trim();
/** `nvme0n1` */
export const shortPath = (path: string): string => path.replace(/^\/dev\//, "");
export const nameOf = ({ model, path }: HostDisk): string => model || path;
const usesOf = ({ use, partitions }: HostDisk) => [use, ...partitions.map(({ use }) => use)].filter((use): use is string => !!use);
/** Everything that is on it, in a few words: said before it is lost. */
export const contentsOf = (disk: HostDisk): string => usesOf(disk).join(", ") || (disk.partitions.length ? `${disk.partitions.length} partitions` : "Vide");
/** Whether the host lives on it, or something is mounted from it: it is not to be touched. */
export const isInUse = (disk: HostDisk): boolean => disk.isMounted || disk.partitions.some(({ isMounted }) => isMounted) || usesOf(disk).some(use => ["LVM", "ZFS", "BIOS boot", "EFI", "Ceph OSD", "Device Mapper"].includes(use));
export const healthWords: Record<Health, { text: string; tint: string }> = { good: { text: "Sain", tint: "var(--good)" }, failing: { text: "Sur le point de lâcher", tint: "var(--danger)" }, unknown: { text: "Santé inconnue", tint: "var(--muted)" } };

export const poolNature = ({ kind, group }: DiskPool): string => ({ lvm: "Groupe LVM", lvmthin: `LVM-thin dans ${group}`, zfs: "ZFS", directory: "Dossier" })[kind];
/** A mirror that has lost a disk still works, and is about to lose everything. */
export const isDegraded = ({ state }: DiskPool): boolean => state !== undefined && state !== "ONLINE";
/** Proxmox installs itself in a group called `pve`, or in a pool called `rpool`. */
export const holdsSystem = ({ kind, name }: DiskPool): boolean => (kind === "lvm" && name === "pve") || (kind === "zfs" && name === "rpool");

type Unit = "count" | "hours" | "minutes" | "celsius" | "alarm" | /** So many bytes each. */ number;
/** What an NVMe disk says is the same for all of them. A SATA disk may have words of its own, which are left as they are. The last ones matter less. */
const known: Record<string, [title: string, unit?: Unit, matters?: boolean]> = {
  "Power On Hours": ["En marche", "hours"], Power_On_Hours: ["En marche", "hours"], Temperature: ["Température", "celsius"], Temperature_Celsius: ["Température", "celsius"], Airflow_Temperature_Cel: ["Température", "celsius"],
  "Data Units Written": ["Écrit en tout", 512_000], "Data Units Read": ["Lu en tout", 512_000], Total_LBAs_Written: ["Écrit en tout", 512], "Percentage Used": ["Usure"], Wear_Leveling_Count: ["Usure"], "Available Spare": ["Réserve"], "Critical Warning": ["Alerte", "alarm"],
  "Power Cycles": ["Mises sous tension"], Power_Cycle_Count: ["Mises sous tension"], "Unsafe Shutdowns": ["Coupures brutales"], "Media and Data Integrity Errors": ["Erreurs de données"], Reported_Uncorrect: ["Erreurs non corrigées"], UDMA_CRC_Error_Count: ["Erreurs de câble"],
  Reallocated_Sector_Ct: ["Secteurs remplacés"], Current_Pending_Sector: ["Secteurs en attente"], Offline_Uncorrectable: ["Secteurs perdus"],
  "Available Spare Threshold": ["Réserve minimale", "count", false], "Error Information Log Entries": ["Erreurs notées", "count", false], "Host Read Commands": ["Lectures", "count", false], "Host Write Commands": ["Écritures", "count", false], "Controller Busy Time": ["Temps d’activité", "minutes", false],
  "Warning Comp. Temperature Time": ["Temps passé trop chaud", "minutes", false], "Critical Comp. Temperature Time": ["Temps en surchauffe", "minutes", false],
};
/** smartctl counts the American way: `14,384`, `100%`, `26 Celsius`, `14,930,911 [7.64 TB]`, `31 (Min/Max 20/45)`, `21336h+08m+03.500s`. */
function say(raw: string, unit: Unit): string {
  if (unit === "alarm") return raw === "0x00" ? "Aucune" : raw;
  const digits = raw.match(/^[0-9][0-9,]*/)?.[0];
  if (!digits) return raw;
  const value = Number(digits.replaceAll(",", "")), number = value.toLocaleString("fr-FR"), rest = raw.slice(digits.length);
  if (typeof unit === "number") return amount(value * unit);
  return unit === "hours" ? `${number}\u00A0h` : unit === "minutes" ? `${number}\u00A0min` : unit === "celsius" ? `${number}\u00A0°C` : rest === "" ? number : rest === "%" ? `${number}\u00A0%` : raw;
}
/** What matters first, then the rest. */
export function linesOf(facts: Fact[]): { title: string; value: string; isKnown: boolean; isFailing: boolean }[] {
  const lines = facts.map(({ name, value, isFailing }) => {
    const key = name.split(/\s+/).join(" "), sensor = key.match(/^Temperature Sensor (\d+)$/)?.[1], [title, unit = "count", matters = true] = sensor ? [`Capteur ${sensor}`, "celsius" as const, false] : (Object.hasOwn(known, key) ? known[key]! : [name.replaceAll("_", " "), "count" as const, false]);
    return { title, value: say(value, unit), isKnown: matters, isFailing };
  });
  const isFirst = ({ isKnown, isFailing }: (typeof lines)[number]) => isKnown || isFailing;
  return [...lines.filter(isFirst), ...lines.filter(line => !isFirst(line))];
}
