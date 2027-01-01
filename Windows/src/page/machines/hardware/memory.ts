import type { Configuration } from "../../proxmox/configuration/configuration.ts";
import { settings, virtual } from "../../proxmox/configuration/settings.ts";

const mebibyte = 1024 ** 2, gibibyte = 1024 ** 3, tebibyte = 1024 ** 4;

/** `10 Go`, `2,25 Go`, `3000 Mo`: never rounded, since it is what will be written. Proxmox only counts whole Mo. */
export function sayMemory(bytes: number): string {
  const [size, unit] = ([[tebibyte, "To"], [gibibyte, "Go"]] as const).find(([size]) => bytes >= size && (bytes * 4) % size === 0) ?? [mebibyte, "Mo"];
  return `${(bytes / size).toLocaleString("fr-FR", { maximumFractionDigits: 2, useGrouping: false })}\u00A0${unit}`;
}

/**
 * Reads `4`, `1,5 Go`, `1536 Mo`, `2g`.
 * A number alone is in the unit of the amount it replaces, unless that makes no sense: nobody means 3 Mo, nor 512 Go on a host that has 16.
 */
export function readMemory(text: string, instead: number, host = Number.POSITIVE_INFINITY): number | undefined {
  const [, digits = "", unit = ""] = text.toLowerCase().replace(/\s/g, "").replace(",", ".").match(/^(\d+\.?\d*|\.\d+)([a-z]*)$/) ?? [], number = Number(digits);
  if (!digits || number >= 1e6) return undefined;
  const size = /^m(o|b|io|ib)?$/.test(unit) ? mebibyte : /^g(o|b|io|ib)?$/.test(unit) ? gibibyte : /^t(o|b|io|ib)?$/.test(unit) ? tebibyte
    : unit ? undefined : instead < gibibyte ? (number < 16 ? gibibyte : mebibyte) : number >= 128 && number * gibibyte > host ? mebibyte : gibibyte;
  return size && Math.round((number * size) / mebibyte) * mebibyte;
}

/** What a virtual machine takes its memory by. Pages of 2 Mo are what `any` falls back to. */
export const pageOf = (configuration: Configuration): number => ({ "": mebibyte, "1024": gibibyte })[configuration.get(virtual.hugePages)] ?? 2 * mebibyte;

/** Proxmox does not start a machine that has huge pages without NUMA, or whose memory is not made of whole ones: they come with both. @param kept what the server has: NUMA goes back to how it was, rather than with something nobody asked for */
export function withHugePages(configuration: Configuration, size: string, kept: Configuration): Configuration {
  const changed = configuration.with(virtual.hugePages, size);
  if (!size) return changed.with(virtual.keepsHugePages, false).with(virtual.hasNUMA, kept.get(virtual.hasNUMA));
  const page = pageOf(changed);
  return changed.with(virtual.hasNUMA, true).with(settings.memory, Math.ceil(changed.get(settings.memory) / page) * page);
}

/** What the host always leaves it, when it may take the rest. Nothing when it must leave it everything, or when there is no balloon at all. */
export const guaranteedIn = (configuration: Configuration): number | undefined => {
  const least = configuration.get(virtual.minimumMemory);
  return least ? Math.min(least, configuration.get(settings.memory)) : undefined;
};
