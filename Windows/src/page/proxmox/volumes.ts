import * as v from "valibot";
import { flag, number, text } from "./loose.ts";

/** A file or a disk on a storage. */
export type Volume = {
  /** `local:backup/vzdump-lxc-109-2026_10_28-02_41_12.tar.zst` */
  id: string;
  /** `backup`, `iso`, `vztmpl`, `images`, `rootdir`, `snippets`, `import`. */
  content: string;
  format: string;
  /** In bytes. */
  size: number;
  /** What it really takes, when the storage says so. */
  used: number | undefined;
  /** In seconds. */
  createdAt: number | undefined;
  /** The machine it belongs to. */
  machine: number | undefined;
  notes: string;
  isProtected: boolean;
  /** Of a backup, by a Proxmox Backup Server. */
  check: "ok" | "failed" | undefined;
  isEncrypted: boolean;
};

const Entries = v.array(v.object({
  volid: text, content: v.nullish(text, ""), format: v.nullish(text, ""), size: v.nullish(number, 0), used: v.nullish(number), ctime: v.nullish(number), vmid: v.nullish(number),
  notes: v.nullish(text, ""), protected: v.nullish(flag, false), verification: v.nullish(v.object({ state: text })), encrypted: v.nullish(text),
}));

export const readVolumes = (entries: unknown): Volume[] =>
  v.parse(Entries, entries).map(({ volid, content, format, size, used, ctime, vmid, notes, protected: isProtected, verification, encrypted }) => ({
    id: volid, content, format, size, used: used ?? undefined, createdAt: ctime ?? undefined, machine: vmid || undefined, notes: notes.trim(), isProtected,
    check: verification ? (verification.state === "ok" ? "ok" : "failed") : undefined, isEncrypted: !!encrypted && encrypted !== "0",
  }));

/** `vzdump-lxc-109-2026_10_28-02_41_12.tar.zst` */
export const fileName = (id: string): string => id.split("/").at(-1) ?? id;
