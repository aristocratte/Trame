import { HardDrive, LayoutGrid, List, type LucideIcon, Plus, Settings } from "lucide-react";
import { amount } from "../design/format.ts";
import type { SearchText } from "../design/search.ts";
import { wallOptions } from "../firewall/settings.tsx";
import { type Command, commandAsked, commandWords, courseOf, mainCommands, refusalOf, type Situation } from "../machines/commands.ts";
import { hardwareEntries } from "../machines/hardware/entries.ts";
import type { AnyOption } from "../machines/option.ts";
import { optionEntries } from "../machines/options/entries.ts";
import { summaryOptions } from "../machines/summary/NotesBlock.tsx";
import { type MachineTab, machineTabs, tabWords } from "../machines/tabs.ts";
import { type Cluster, free, type Machine, type Storage } from "../proxmox/cluster.ts";
import type { Configuration } from "../proxmox/configuration/configuration.ts";
import type { Known, Session } from "../servers/session.ts";
import { isSetting } from "../settings/settings.ts";
import { sections, type Subject } from "../shell/place.ts";
import { sectionWords } from "../shell/sections.ts";
import { machineIcon, reference, standing } from "../words/machines.ts";
import { everydayNames, tabNames } from "./words.ts";

/** Something the search leads to. @property detail what is worth knowing before going there: what is left on a storage, what a setting is at */
export type Item = { id: string; title: string; icon: LucideIcon; tint?: string | undefined; detail?: string | undefined; text: SearchText; choose: () => void };
type Words = Omit<SearchText, "title">;
const item = (id: string, title: string, icon: LucideIcon, choose: () => void, words: Words = {}, more: Pick<Item, "detail" | "tint"> = {}): Item => ({ id, title, icon, choose, text: { title, ...words }, ...more });

const kinds: Record<Machine["kind"], string> = { virtualMachine: "machine virtuelle vm qemu", container: "machine conteneur container ct lxc" };
const ownerOf = (machine: Machine) => `${machine.name} ${reference(machine)} ${kinds[machine.kind]}`;
/** What is kept there, in the words of who looks for it. */
const contentsOf = ({ accepts }: Storage) => Object.entries({ iso: "iso images installation", backup: "sauvegardes backup", vztmpl: "modèles templates" }).filter(([content]) => accepts.includes(content)).map(([, words]) => words).join(" ");

export const newMachineItem = (open: (subject: Subject) => void): Item => item("new", "Nouvelle machine", Plus, () => open({ is: "newMachine", tab: "summary" }), { otherNames: ["créer une machine", "nouveau conteneur", "installer un système", "ajouter une machine", "create"], keywords: "new vm virtuelle qemu conteneur container ct lxc iso template modèle" });

export const machineItems = ({ addresses }: Known, cluster: Cluster, open: (subject: Subject) => void): Item[] =>
  cluster.machines.map(machine => item(`machine ${machine.id}`, machine.name, machineIcon(machine), () => open({ is: "machine", id: machine.id, tab: "summary" }), { name: reference(machine), keywords: [kinds[machine.kind], ...machine.tags, ...(addresses[machine.id] ?? [])].join(" ") }, { tint: standing(machine, cluster).tint, detail: reference(machine) }));

export const storageItems = ({ nodes, storages }: Cluster, open: (subject: Subject) => void): Item[] =>
  storages.map(storage => item(`storage ${storage.id}`, storage.name, HardDrive, () => open({ is: "storage", id: storage.id }), { otherNames: ["stockage"], keywords: `storage espace libre place ${storage.node} ${contentsOf(storage)}` }, {
    // Each node of a cluster has its own `local-lvm`.
    detail: [nodes.length > 1 && !storage.isShared && storage.node, storage.usage ? `${amount(free(storage.usage))} libres` : "Absent"].filter(Boolean).join("\u2003"),
  }));

/** The parts of the server itself. A machine has a console and a firewall too. @param isNamed whether nothing else says what they are about */
export const sectionItems = (session: Session, open: (subject: Subject) => void, isNamed: boolean): Item[] =>
  sections.map(section => { const { title, icon, otherNames, keywords } = sectionWords[section]; return item(`host ${section}`, isNamed ? `${title} du serveur` : title, icon, () => open({ is: "host", section }), { otherNames, keywords, owner: `${session.server.name} hôte proxmox` }, isNamed ? { detail: session.server.name } : {}); });
export const settingsItem = (): Item => item("settings", "Réglages de Trame", Settings, () => isSetting.set(true), { otherNames: ["préférences", "apparence", "thème"], keywords: "sombre clair notifications settings" });

/** The server itself, its parts, and what it has done. */
export const serverItems = (session: Session, known: Known, cluster: Cluster, open: (subject: Subject) => void): Item[] => {
  const version = known.hosts[cluster.nodes[0]?.id ?? ""]?.version;
  return [
    item("server", session.server.name, LayoutGrid, () => open({ is: "server" }), { otherNames: ["serveur", "vue d’ensemble", "accueil"], keywords: "hôte nœud node" }, { detail: version && `Proxmox VE ${version}` }), ...sectionItems(session, open, true),
    item("tasks", "Toutes les tâches", List, () => open({ is: "tasks" }), { keywords: "tasks journal historique logs" }, { detail: session.server.name }),
  ];
};

// What can be done to the machine on show, and set.

/** The one the page is about. */
export type Target = { situation: Situation; configuration: Configuration | undefined; open: (subject: Subject) => void };
const everyCommand = Object.keys(commandWords) as Command[];
const commandItem = (command: Command, { situation: { machine } }: Target, detail: string | undefined): Item => {
  const { title, icon, otherNames } = commandWords[command];
  return item(`command ${command}`, "form" in courseOf(command, machine) ? `${title}…` : title, icon, () => commandAsked.set(command), { otherNames, owner: ownerOf(machine) }, { detail });
};
/** Those that would go through now. */
export const commandItems = (target: Target): Item[] => everyCommand.filter(command => !refusalOf(command, target.situation)).map(command => commandItem(command, target, target.situation.machine.name));
/** The others, each with the reason why it would not. */
export const refusedItems = (target: Target): Item[] => everyCommand.flatMap(command => { const reason = refusalOf(command, target.situation); return reason ? [commandItem(command, target, reason)] : []; });
/** What is most often asked of it. Its section already says which machine it is about. */
export const usualItems = (target: Target): Item[] => [...mainCommands(target.situation), "takeSnapshot" as const, "backUp" as const].filter(command => !refusalOf(command, target.situation)).map(command => commandItem(command, target, undefined));

export const tabItems = ({ situation: { machine }, open }: Target): Item[] => machineTabs.map(tab => item(`tab ${tab}`, tabWords[tab].title, tabWords[tab].icon, () => open({ is: "machine", id: machine.id, tab }), { ...tabNames[tab], owner: ownerOf(machine) }));

/** What a setting is at, when a few words are enough to say it. Nothing for what is not set. */
function presentValue({ setting }: AnyOption, configuration: Configuration): string | undefined {
  const value: unknown = configuration.get(setting), text = Array.isArray(value) ? value.join(", ") : value;
  if (typeof text === "boolean") return text ? "Activé" : "Désactivé";
  // Every amount in a configuration is a memory, and none of it is a way to turn something off.
  if (typeof text === "number") return Math.abs(text) >= 1024 ** 2 ? amount(text) : ["memory", "swap", "balloon", "balloon.device"].includes(setting.id) ? undefined : String(text);
  return typeof text === "string" && text && text.length <= 28 && !/[\n,=*]/.test(text) ? text : undefined;
}
/** « Conteneur privilégié » is the contrary of its setting, and two others are shown in other words than they are written. */
const untold = new Set(["unprivileged", "cores.all", "balloon.device", "cipassword", "localtime"]);

/** The settings of its pages, those touched most often first. */
export function settingItems({ situation: { machine }, configuration, open }: Target): Item[] {
  const ids = new Set<string>(), pages: [MachineTab, AnyOption[]][] = [["options", optionEntries(machine.kind)], ["hardware", hardwareEntries(machine.kind)], ["summary", summaryOptions], ["firewall", Object.values(wallOptions)]];
  return pages.flatMap(([tab, options]) => {
    // Two rows of a page may set the same thing, or have the same name. « Pare-feu » is also the one of its tab.
    const titles = new Set([tabWords[tab].title]);
    return options.filter(({ setting: { id }, title }) => !ids.has(id) && !titles.has(title) && (ids.add(id), titles.add(title), true)).map(option => {
      const { setting: { id }, title, icon, keywords = "" } = option, detail = configuration && tab !== "firewall" && !untold.has(id) ? presentValue(option, configuration) : undefined;
      return item(`setting ${id}`, title, icon, () => open({ is: "machine", id: machine.id, tab, setting: id }), { otherNames: everydayNames(option), name: id, keywords, owner: ownerOf(machine) }, { detail });
    });
  });
}
