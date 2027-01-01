import type { Ends } from "../../../bridge.ts";
import { contains, type Guess, guess, least, most, type Range, rangeIn, surely, writeRange } from "../../firewall/address.ts";
import { AddressBook, type Arrival, isAbout, type Passage, passageOf, unfolded } from "../../firewall/rules.ts";
import { changed, type Firewall, type Group, newRule, noFirewall, type Rule, wall } from "../../proxmox/firewall.ts";

/**
 * All that stands between a network and one host, as Proxmox builds it: `enable_host_firewall` in its code.
 * @property whole that of every host @property localNetwork the one the host stands in, `192.168.1.0/24`. Nothing as long as nobody knows.
 */
export type HostWall = { whole: Firewall; own: Firewall; groups: Group[]; localNetwork: Range | undefined };

export const isUp = ({ whole, own }: HostWall): boolean => whole.options.get(wall.isOn) && own.options.get(wall.isHostFiltered);
/** Those of the host come first, so that they can say otherwise than those of all. */
export const rulesOf = ({ whole, own }: HostWall): Rule[] => [...own.rules, ...whole.rules];
export const bookOf = ({ whole }: HostWall): AddressBook => new AddressBook(noFirewall, whole);
/** Let in whatever the rules say, unless one turns it away. An alias of this name takes the place of the network Proxmox finds. */
export const trustedNetwork = (own: HostWall): Range | undefined => rangeIn(bookOf(own).alias("local_network")?.address ?? "") ?? own.localNetwork;
/** What gets through. The local network comes in first: nobody has to write that. */
export const passageThrough = (own: HostWall, direction: "in" | "out"): Passage => passageOf(direction, { ...noFirewall, options: own.whole.options, rules: rulesOf(own) }, direction === "in" && trustedNetwork(own) ? ["réseau local"] : []);

/** Whether a new connection gets in. */
export function lets(own: HostWall, arrival: Arrival): Guess {
  const outcomes = new Set<boolean>();
  if (!isUp(own)) return guess.yes;
  for (const { isAbout, letsIn } of stepsOf(own, arrival)) {
    if (isAbout !== guess.no) outcomes.add(letsIn);
    // The first that is about it decides.
    if (isAbout === guess.yes) break;
  }
  return outcomes.size === 1 ? surely(outcomes.has(true)) : guess.unsure;
}
function stepsOf(own: HostWall, arrival: Arrival): { isAbout: Guess; letsIn: boolean }[] {
  const book = bookOf(own), { source, transport, port = -1 } = arrival, near = trustedNetwork(own);
  // Two sets mean something to Proxmox by their names alone.
  const isIn = (set: string): Guess => (!book.set(set) ? guess.no : source ? book.covers(`+${set}`, source) : guess.unsure), isNear = near && source ? surely(contains(near, source)) : guess.unsure;
  // Its pages, SSH, the screens of the machines and their moves between hosts.
  const isForManagement = surely(transport === "tcp" && [[22, 22], [3128, 3128], [5900, 5999], [8006, 8006], [60_000, 60_050]].some(([first, last]) => port >= first! && port <= last!));
  return [
    { isAbout: isIn("blacklist"), letsIn: false }, ...unfolded(rulesOf(own), "in", own.groups).map(rule => ({ isAbout: isAbout(rule, arrival, book), letsIn: rule.action === "ACCEPT" })),
    { isAbout: least([most([isNear, isIn("management")]), isForManagement]), letsIn: true }, { isAbout: guess.yes, letsIn: own.whole.options.get(wall.incomingPolicy) === "ACCEPT" },
  ];
}

/** The ways into a host from afar. */
export const doors = { pages: 8006, shell: 22 } as const;
export type Door = keyof typeof doors;

/** Every device of the person, whatever the network it is on. */
const tailscale = ["100.64.0.0/10", "fd7a:115c:a1e0::/48"].flatMap(text => rangeIn(text) ?? []), isTailscale = (range: Range) => tailscale.some(all => contains(all, range));

/** Where this computer stands in front of the server. @property visitor the address the server sees. Nothing when nobody can tell from here: a router or a proxy on the way puts its own in its place. */
export type Doorstep = { visitor: Range | undefined; server: Range | undefined };
export function doorstepOf(ends: Ends | undefined, localNetwork: Range | undefined): Doorstep {
  const visitor = rangeIn(ends?.source ?? ""), server = rangeIn(ends?.destination ?? ""), isDirect = visitor && server && ((isTailscale(visitor) && isTailscale(server)) || (localNetwork && contains(localNetwork, visitor) && contains(localNetwork, server)));
  return isDirect ? { visitor, server } : { visitor: undefined, server: undefined };
}
export const arrivalAt = ({ visitor, server }: Doorstep, door: Door): Arrival => ({ source: visitor, destination: server, transport: "tcp", port: doors[door], card: visitor && isTailscale(visitor) ? "tailscale0" : undefined });
/** Whether a new connection from this computer would get to the pages of the server. */
export const openness = (own: HostWall, doorstep: Doorstep): Guess => lets(own, arrivalAt(doorstep, "pages"));

/** Who gets in once the firewall is up. `asWritten`: the local network, and those the rules speak of already. */
export type Opening = { is: "asWritten" | "everybody" } | { is: "tailscale" | "thisComputer"; range: Range };
export const isSameOpening = (a: Opening, b: Opening): boolean => a.is === b.is;
/** The rule that has to be added: the pages of the server and SSH, for whoever it is. */
export function ruleFor(opening: Opening): Rule | undefined {
  const comment = { asWritten: undefined, tailscale: "Tailscale", thisComputer: "Cet ordinateur", everybody: "Accès au serveur" }[opening.is];
  return comment ? newRule({ proto: "tcp", dport: Object.values(doors).sort((a, b) => a - b).join(","), comment, ...("range" in opening ? { source: writeRange(opening.range) } : {}) }) : undefined;
}
/** As it will be, with the rule on top that lets somebody in. */
export function raised(own: HostWall, opening: Opening): HostWall {
  const whole = { ...own.whole, options: own.whole.options.with(wall.isOn, true) }, rule = ruleFor(opening);
  return { ...own, whole: rule ? changed(whole, { is: "addRule", rule }) : whole };
}
/** Those that would not shut this computer out, from the narrowest to the widest. */
export function openingsFor(own: HostWall, doorstep: Doorstep): Opening[] {
  const { visitor } = doorstep, near = trustedNetwork(own), range = tailscale.find(all => visitor && contains(all, visitor)) ?? tailscale[0], isOpen = openness(raised(own, { is: "asWritten" }), doorstep) === guess.yes;
  const isWritten = ({ source, proto, dport }: Rule) => own.whole.rules.some(rule => rule.isOn && rule.direction === "in" && rule.action === "ACCEPT" && rule.source === source && rule.proto === proto && rule.dport === dport);
  const all: Opening[] = [{ is: "asWritten" }, ...(visitor && !(near && contains(near, visitor)) ? [{ is: "thisComputer" as const, range: visitor }] : []), ...(range ? [{ is: "tailscale" as const, range }] : []), { is: "everybody" }];
  return all.filter(opening => {
    // The same rule further down says nothing more, unless another above it turns everybody away.
    const rule = ruleFor(opening);
    return !(isOpen && rule && isWritten(rule)) && openness(raised(own, opening), doorstep) !== guess.no;
  });
}
/** Chosen beforehand: the narrowest that surely lets this computer in, with all the devices of the person rather than this one alone. */
export function advisedOpening(own: HostWall, doorstep: Doorstep): Opening {
  const sure = openingsFor(own, doorstep).filter(opening => openness(raised(own, opening), doorstep) === guess.yes);
  return sure.find(({ is }) => is !== "thisComputer") ?? sure[0] ?? { is: "everybody" };
}
