import type { Role } from "../proxmox/accounts.ts";
import { type Area, allAreas, areaOf, areas, areasAt, hasContents, sentence } from "./places.ts";
import { highest, type Level, levels, privilegeNamed, privileges, settingPrivileges, sharing } from "./privileges.ts";

/** What a role allows somewhere, in the words of the person who will do it. @property title « Utiliser » @property detail « Voir son état, ouvrir la console, démarrer et arrêter » @property share of all that can be allowed there, 0 to 1 */
export type Meaning = { title: string; detail: string; share: number };

const verbs: Record<Level, string> = { nothing: "Aucun accès", see: "Voir", copy: "Cloner", special: "Utiliser", use: "Utiliser", configure: "Configurer", administer: "Administrer", everything: "Administrer" };
const levelOf = (allowed: Iterable<string>) => highest([...allowed].map(name => privilegeNamed(name).level));
const listed = new Intl.ListFormat("fr-FR", { type: "conjunction" });

/** Those of a role that mean something there. A role on storages gives nothing on a machine. */
export const privilegesAt = (role: Pick<Role, "privileges">, path: string): Set<string> => new Set(role.privileges.filter(name => {
  const area = areaOf(name);
  return name === sharing || (area ? areasAt(path).includes(area) : path === "/");
}));

function wordsFor(allowed: Set<string>): string[] {
  let known = privileges.filter(({ name }) => allowed.has(name));
  if (settingPrivileges.every(name => allowed.has(name))) known = [...known.filter(({ name }) => !settingPrivileges.includes(name)), { name: "", words: "changer tous ses réglages", level: "configure" }];
  // Whoever can do several things can see what he does them to.
  if (known.length > 2) known = known.filter(({ level }) => level !== "see");
  const names = new Set(privileges.map(({ name }) => name));
  return [...known.map(({ words }) => words), ...[...allowed].filter(name => !names.has(name)).sort()];
}

/** « Administrer les machines et les stockages, voir le serveur » */
function overviewOf(found: Map<Area, Level>, isSharing: boolean): string {
  const present = [...found.keys()];
  if (!isSharing && present.length > 3 && present.every(area => found.get(area) === "see")) return "Tout, sans rien changer";
  const phrases = [...Map.groupBy(present, area => verbs[found.get(area)!])].map(([verb, those]) => ({ level: levels.indexOf(highest(those.map(area => found.get(area)!))), text: `${verb.toLowerCase()} ${listed.format(those.map(area => areas[area]))}` })).sort((a, b) => b.level - a.level).map(({ text }) => text);
  return sentence([...phrases, ...(isSharing ? [privilegeNamed(sharing).words] : [])].join(", "));
}

/** @param all every role there is, to know what a role could allow and does not @param path on a machine, unless it is said otherwise */
export function meaningOf(role: Pick<Role, "name" | "privileges">, all: Role[], path = "/vms/0"): Meaning {
  const allowed = privilegesAt(role, path), possible = new Set([...all.flatMap(other => [...privilegesAt(other, path)]), ...allowed]), places = areasAt(path), isSharing = allowed.has(sharing), isWhole = allowed.size === possible.size;
  const found = new Map(allAreas.flatMap(area => {
    const own = [...allowed].filter(name => areaOf(name) === area);
    return own.length ? [[area, levelOf(own)] as const] : [];
  })), present = [...found.keys()], words = wordsFor(allowed), level = levelOf(allowed);
  const title = (): string => {
    if (isWhole && isSharing) return "Tout contrôler";
    if (present.length > 1) return verbs[highest([...found.values()])];
    // One right on its own says what it is.
    if (level === "special") return words[0] ? sentence(words[0]) : role.name;
    // Where there are several things to be about, the one it is about is said.
    return verbs[level] + (level !== "nothing" && places.length > 1 && present[0] ? ` ${areas[present[0]]}` : "");
  };
  const detail = (): string => {
    if (!allowed.size) return `Annule tout autre accès à ${places.join() === "machines" && !hasContents(path) ? "cette machine" : "cet endroit"}`;
    if (isWhole) return "Tout, y compris donner des accès";
    if (!isSharing && allowed.size === possible.size - (possible.has(sharing) ? 1 : 0)) return "Tout, sauf donner des accès";
    return present.length > 1 ? overviewOf(found, isSharing) : sentence(words.join(", "));
  };
  return { title: title(), detail: detail(), share: possible.size ? allowed.size / possible.size : 0 };
}

/**
 * What can usefully be given there, from the least to the most. The one that takes everything away comes last.
 *
 * Several roles can allow the same there and differ elsewhere: `others` has all but the one that allows the least elsewhere. Where a role can be about several things, those that are about a single one, other than machines, are there too: they are seldom what is meant.
 */
export function usefulRoles(roles: Role[], path: string): { main: Role[]; others: Role[] } {
  const size = (role: Role) => (role.privileges.length ? privilegesAt(role, path).size : Number.POSITIVE_INFINITY);
  const useful = roles.filter(role => privilegesAt(role, path).size || !role.privileges.length).sort((a, b) => (size(a) === size(b) ? 0 : size(a) - size(b)) || a.privileges.length - b.privileges.length || (a.name < b.name ? -1 : 1));
  const seen = new Set<string>(), main = useful.filter(role => {
    const own = [...privilegesAt(role, path)].sort(), about = new Set(own.map(areaOf).filter(area => area !== undefined)), key = own.join();
    if ((areasAt(path).length > 1 && about.size === 1 && !about.has("machines")) || seen.has(key)) return false;
    seen.add(key);
    return true;
  });
  return { main, others: useful.filter(role => !main.includes(role)) };
}
