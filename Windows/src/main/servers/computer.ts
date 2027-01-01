import { createHash } from "node:crypto";
import { hostname, userInfo } from "node:os";

/** This computer, as servers know it. Each has a token of its own: signing in from another cuts nobody off. */
export type Computer = {
  /** `DESKTOP-4F2K9` */
  name: string;
  /** Four characters of its own: two computers often have the same name. */
  mark: string;
};

export function thisComputer(): Computer {
  const name = hostname().replace(/\.local$/, "");
  return { name, mark: createHash("sha256").update(`${name}\n${userInfo().username}\n${process.platform}`).digest("hex").slice(0, 4) };
}

/**
 * `trame-desktop-4f2k9-7c1e`. Always the same here: signing in again replaces the token instead of leaving another behind.
 * Proxmox checks who opens a console against the whole of `user@realm!name`, in 64 characters at most.
 */
export function tokenName({ name, mark }: Computer, user: string): string {
  const words = name.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase().split(/[^a-z0-9]+/).filter(Boolean).join("-");
  const room = Math.max(0, 64 - `${user}!trame--${mark}`.length);
  return ["trame", words.slice(0, room).replace(/^-+|-+$/g, ""), mark].filter(Boolean).join("-");
}
