import type { Machine } from "../proxmox/cluster.ts";

/** Why Proxmox would turn down a name for a machine. Parts separated by dots, each starting and ending with a letter or a digit. */
export const nameFlaw = (name: string): string | undefined =>
  name.length <= 253 && name.split(".").every(part => part.length <= 63 && /^[a-z0-9]([a-z0-9-]*[a-z0-9])?$/i.test(part)) ? undefined : "Des lettres, des chiffres et des tirets";

export function numberFlaw(number: string, others: readonly Machine[]): string | undefined {
  if (!/^\d+$/.test(number) || Number(number) < 100 || Number(number) > 999_999_999) return "Un nombre à partir de 100";
  const owner = others.find(({ id }) => id === Number(number));
  return owner && `Pris par ${owner.name}`;
}

/** `web-copie`, then `web-copie-2`. */
export function copyName({ name }: Machine, others: readonly Machine[]): string {
  const copy = `${name.replace(/[^a-z0-9.-]/gi, "-")}-copie`, isTaken = (name: string) => others.some(other => other.name === name);
  let rank = 1;
  while (isTaken(rank > 1 ? `${copy}-${rank}` : copy)) rank += 1;
  return rank > 1 ? `${copy}-${rank}` : copy;
}
