import type { Configuration } from "../../proxmox/configuration/configuration.ts";
import { settings, virtual } from "../../proxmox/configuration/settings.ts";

/** How a virtual machine sees its processors: so many sockets of so many cores, and how many of them are there when it starts. */
export const totalIn = (configuration: Configuration): number => Math.max(1, configuration.get(virtual.sockets)) * Math.max(1, configuration.get(settings.cores) ?? 1);

/** Between as many sockets as before, which takes a multiple of them. Proxmox does not start a machine that plugs in more than it has. */
export function withTotal(configuration: Configuration, total: number): Configuration {
  const sockets = Math.max(1, configuration.get(virtual.sockets)), cores = Math.max(1, Math.ceil(total / sockets)), plugged = configuration.get(virtual.pluggedProcessors);
  return configuration.with(settings.cores, cores).with(virtual.pluggedProcessors, plugged === null ? null : Math.min(plugged, sockets * cores));
}
/** The same total between other sockets. */
export const withSockets = (configuration: Configuration, sockets: number): Configuration => configuration.with(virtual.sockets, sockets).with(settings.cores, totalIn(configuration) / sockets);
/** The numbers of sockets that can share the total evenly. Proxmox stops at 128. */
export const splitsOf = (total: number): number[] => Array.from({ length: Math.min(total, 128) }, (_, index) => index + 1).filter(sockets => total % sockets === 0);

/** Threads of a host, as Proxmox writes them: `0,5,8-11`. Nothing when it cannot be read. */
export function readThreads(text: string): Set<number> | undefined {
  const threads = new Set<number>();
  for (const part of text.replace(/\s/g, "") ? text.replace(/\s/g, "").split(",") : []) {
    const [, first = "", last = first] = part.match(/^(\d+)(?:-(\d+))?$/) ?? [];
    // Nobody has more threads than that, and `0-999999999` would take a while.
    if (!first || Number(first) > Number(last) || Number(last) >= 8192) return undefined;
    for (let thread = Number(first); thread <= Number(last); thread += 1) threads.add(thread);
  }
  return threads;
}
/** Neighbours in one go, as Proxmox writes them back. */
export function writeThreads(threads: Iterable<number>): string {
  const runs: [number, number][] = [];
  for (const thread of [...threads].sort((a, b) => a - b)) {
    const last = runs.at(-1);
    if (last && last[1] + 1 === thread) last[1] = thread;
    else runs.push([thread, thread]);
  }
  return runs.map(([first, last]) => (first === last ? String(first) : `${first}-${last}`)).join(",");
}
/** @param count how many the host has, when it says so */
export function threadsFlaw(text: string, count: number | undefined): string | undefined {
  const threads = readThreads(text);
  if (!threads) return "Des numéros, par exemple 0,5,8-11";
  return count !== undefined && [...threads].some(thread => thread >= count) ? `L’hôte s’arrête au thread ${count - 1}` : undefined;
}

/** What Proxmox lets a machine say about its processor, whatever its type. */
export const processorFlags: { name: string; group: "speed" | "intel" | "amd"; title: string; help: string; since?: string }[] = [
  { name: "aes", group: "speed", title: "Chiffrement AES", help: "Chiffre avec les instructions du processeur." },
  { name: "pdpe1gb", group: "speed", title: "Pages de 1\u00A0Go", help: "Laisse le système de la machine utiliser des pages de mémoire de 1\u00A0Go." },
  { name: "hv-tlbflush", group: "speed", title: "Windows sur hôte chargé", help: "Accélère Windows quand l’hôte est surchargé. Peut causer des écrans bleus sur de vieux processeurs." },
  { name: "hv-evmcs", group: "speed", title: "Hyper-V imbriqué", help: "Accélère les machines virtuelles lancées dans Windows. Intel seulement." },
  { name: "nested-virt", group: "speed", title: "Virtualisation imbriquée", help: "Laisse la machine lancer ses propres machines virtuelles. Demande un type de la même marque que l’hôte.", since: "9.1" },
  { name: "pcid", group: "intel", title: "Meltdown à moindre coût", help: "Réduit le coût du correctif de Meltdown, de Westmere à Ivy Bridge." },
  { name: "spec-ctrl", group: "intel", title: "Spectre", help: "Améliore la protection contre Spectre sur Intel." },
  { name: "ssbd", group: "intel", title: "Spectre v4", help: "Protège de Speculative Store Bypass sur Intel." },
  { name: "md-clear", group: "intel", title: "MDS", help: "Dit au système de la machine que la faille MDS est corrigée." },
  { name: "ibpb", group: "amd", title: "Spectre", help: "Améliore la protection contre Spectre sur AMD." },
  { name: "virt-ssbd", group: "amd", title: "Spectre v4", help: "Protège de Speculative Store Bypass sur AMD." },
  { name: "amd-ssbd", group: "amd", title: "Spectre v4, plus rapide", help: "Rend cette protection plus rapide sur AMD, avec virt-ssbd." },
  { name: "amd-no-ssb", group: "amd", title: "Épargné par Spectre v4", help: "Dit au système de la machine que l’hôte AMD n’est pas concerné." },
];

type Family = "custom" | "generic" | "intel" | "amd";
export const familyNames: Record<Family, string> = { custom: "Les vôtres", generic: "Sans marque", intel: "Intel", amd: "AMD" };
/** When the first processors of each kind were sold: the newer, the more it can do, and the fewer servers can run it. The most precise names first: `x86-64-v2-AES` is not `x86-64-v2`. */
const generations: [name: string, family: Family, year: number][] = [
  ["x86-64-v4", "generic", 2017], ["x86-64-v3", "generic", 2013], ["x86-64-v2-AES", "generic", 2010], ["x86-64-v2", "generic", 2008],
  ["GraniteRapids", "intel", 2024], ["SierraForest", "intel", 2024], ["SapphireRapids", "intel", 2023], ["Icelake-Server", "intel", 2021], ["Cooperlake", "intel", 2020], ["Icelake-Client", "intel", 2019], ["Cascadelake-Server", "intel", 2019],
  ["Skylake-Server", "intel", 2017], ["KnightsMill", "intel", 2017], ["Skylake-Client", "intel", 2015], ["Broadwell", "intel", 2014], ["Haswell", "intel", 2013], ["IvyBridge", "intel", 2012], ["SandyBridge", "intel", 2011], ["Westmere", "intel", 2010],
  ["Nehalem", "intel", 2008], ["Penryn", "intel", 2007], ["Conroe", "intel", 2006], ["core2duo", "intel", 2006], ["coreduo", "intel", 2006], ["pentium3", "intel", 1999], ["pentium2", "intel", 1997], ["pentium", "intel", 1993], ["486", "intel", 1989],
  ["EPYC-Turin", "amd", 2024], ["EPYC-Genoa", "amd", 2022], ["EPYC-Milan", "amd", 2021], ["EPYC-Rome", "amd", 2019], ["EPYC", "amd", 2017], ["Opteron_G5", "amd", 2012], ["Opteron_G4", "amd", 2011], ["Opteron_G3", "amd", 2007], ["Opteron_G2", "amd", 2006],
  ["Opteron_G1", "amd", 2003], ["phenom", "amd", 2007], ["athlon", "amd", 1999],
];
type Model = { name: string; family: Family; year: number | undefined };
export function modelNamed(name: string): Model {
  const [, family = "generic", year] = generations.find(([start]) => name === start || name.startsWith(`${start}-`)) ?? [];
  return name.startsWith("custom-") ? { name, family: "custom", year: undefined } : { name, family, year };
}
/** By family, newest first. */
export const groupedModels = (names: string[]): { family: Family; models: Model[] }[] =>
  (Object.keys(familyNames) as Family[]).map(family => ({ family, models: names.map(modelNamed).filter(model => model.family === family).sort((a, b) => (b.year ?? 0) - (a.year ?? 0) || a.name.localeCompare(b.name, "fr", { numeric: true })) })).filter(({ models }) => models.length);
