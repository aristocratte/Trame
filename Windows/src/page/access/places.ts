import type { Machine } from "../proxmox/cluster.ts";

/** The things rights are about, « les machines ». Proxmox tells them apart by the beginning of their names. */
export const areas = { machines: "les machines", storages: "les stockages", host: "le serveur", accounts: "les comptes", pools: "les pools", networks: "les réseaux virtuels", devices: "les périphériques" } as const;
export type Area = keyof typeof areas;
export const allAreas = Object.keys(areas) as Area[];
const prefixes: Record<string, Area> = { VM: "machines", Datastore: "storages", Sys: "host", User: "accounts", Group: "accounts", Realm: "accounts", Pool: "pools", SDN: "networks", Mapping: "devices" };
export const areaOf = (privilege: string): Area | undefined => prefixes[privilege.split(".")[0]!];

/** With a capital, and nothing else changed: `VM` stays `VM`. */
export const sentence = (text: string): string => text.charAt(0).toUpperCase() + text.slice(1);
/** « Machines » */
export const areaTitle = (area: Area): string => sentence(areas[area].split(" ").slice(1).join(" "));

const stepsOf = (path: string) => path.split("/").filter(Boolean);
/** Whether anything can be under it. */
export const hasContents = (path: string): boolean => !(stepsOf(path).length > 1 && ["vms", "storage", "nodes"].includes(stepsOf(path)[0]!));
const about: Record<string, Area[]> = { vms: ["machines"], storage: ["storages"], pool: ["machines", "storages", "pools"], nodes: ["host"], access: ["accounts"], sdn: ["networks"], mapping: ["devices"] };
/** What a role can be about there: on `/vms/110`, a machine. */
export const areasAt = (path: string): Area[] => about[stepsOf(path)[0] ?? ""] ?? allAreas;

const machineAt = (path: string, machines: Machine[]) => { const [kind, id, ...rest] = stepsOf(path); return kind === "vms" && !rest.length ? machines.find(machine => String(machine.id) === id)?.name : undefined; };
function wordsFor(path: string, machines: Machine[]): { article: string; name: string } {
  const [kind, ...rest] = stepsOf(path), name = rest.join("/"), all: Record<string, { article: string; name: string }> = {
    vms: { article: "", name: "toutes les machines" }, storage: { article: "", name: "tous les stockages" }, pool: { article: "", name: "tous les pools" }, nodes: { article: "", name: "tous les hôtes" },
    access: { article: "les ", name: "comptes et droits" }, sdn: { article: "les ", name: "réseaux virtuels" }, mapping: { article: "les ", name: "périphériques partagés" },
  }, one: Record<string, { article: string; name: string }> = { vms: { article: "", name: machineAt(path, machines) ?? `machine ${name}` }, storage: { article: "le ", name: `stockage ${name}` }, pool: { article: "le ", name: `pool ${name}` }, nodes: { article: "l’", name: `hôte ${name}` } };
  return !kind ? { article: "", name: "tout le serveur" } : (name ? one : all)[kind] ?? { article: "", name: path };
}
/** « Toutes les machines », « Stockage local », `accueil-web` */
export const placeTitle = (path: string, machines: Machine[] = []): string => machineAt(path, machines) ?? sentence(wordsFor(path, machines).name);
/** « donné sur le stockage local » */
export const originOf = (path: string, machines: Machine[] = []): string => { const { article, name } = wordsFor(path, machines); return `donné sur ${article}${name}`; };
