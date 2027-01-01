import { ArrowDownLeft, ArrowLeftRight, ArrowUpRight, Layers, type LucideIcon } from "lucide-react";
import { type Alias, type AddressSet, type Direction, type Firewall, type Group, newRule, noFirewall, type Rule, wall } from "../proxmox/firewall.ts";
import { addressInRule, arePortsUsed, checkedName, contains, Flaw, type Guess, guess, isBetween, isNamed, least, most, portsCover, portsInRule, type Range, rangeIn, spokenAddress, spokenPorts, surely } from "./address.ts";
import { type Service, serviceCovers, serviceNamed, spokenService } from "./services.ts";

/** What becomes of what a rule is about, or of what no rule is about. `DROP` throws away without a word, `REJECT` tells whoever sent it. */
export type Verdict = "ACCEPT" | "DROP" | "REJECT";
export const verdicts: Record<Verdict, { verb: string; outcome: string; tint: string }> = {
  ACCEPT: { verb: "Accepter", outcome: "Accepté", tint: "var(--good)" }, DROP: { verb: "Ignorer", outcome: "Ignoré", tint: "var(--danger)" }, REJECT: { verb: "Refuser", outcome: "Refusé", tint: "var(--danger)" },
};
export const allVerdicts = Object.keys(verdicts) as Verdict[];
export const verdictHelp = "Ignorer (DROP) jette sans répondre, refuser (REJECT) prévient l’expéditeur.";
export const verdictIn = (text: string): Verdict | undefined => (text in verdicts ? (text as Verdict) : undefined);
/** Nothing for a security group, whose own rules decide. */
export const verdictOf = ({ direction, action }: Rule): Verdict | undefined => (direction === "group" ? undefined : verdictIn(action));

export const directions: Record<Direction, { title: string; icon: LucideIcon }> = { in: { title: "Entrant", icon: ArrowDownLeft }, out: { title: "Sortant", icon: ArrowUpRight }, forward: { title: "Traversant", icon: ArrowLeftRight }, group: { title: "Groupe", icon: Layers } };

/** Nothing after it, in the same direction, is ever tried. */
const isAboutEverything = ({ macro, proto, source, sport, dest, dport, iface }: Rule) => ![macro, proto, source, sport, dest, dport, iface].some(Boolean);

/** What it is about: `SSH`, `TCP 8080`, or everything. */
export function subjectOf(rule: Rule): string {
  const { macro, proto, dport } = rule, message = rule["icmp-type"] ?? (arePortsUsed(proto) ? undefined : dport);
  if (macro) return spokenService(serviceNamed(macro));
  if (!proto) return "tout";
  // Older rules have the kind of message where others have their ports.
  if (message) {
    const version = proto === "icmp" ? "" : " IPv6";
    return { "echo-request": `le ping${version}`, "echo-reply": `la réponse au ping${version}`, any: `tout ${proto.toUpperCase()}` }[message] ?? `${proto.toUpperCase()} ${message}`;
  }
  return dport ? `${proto.toUpperCase()} ${spokenPorts(dport)}` : `tout ${proto.toUpperCase()}`;
}

/** A rule as people would say it: « Accepter SSH depuis 192.168.1.0/24 ». @returns parts, those the eye looks for apart from the words that hold them together */
export function sentenceOf(rule: Rule): { text: string; isKey: boolean }[] {
  const verdict = verdictOf(rule), { direction, source, sport, dest } = rule, say = (link: string, key: string) => [{ text: link, isKey: false }, { text: key, isKey: true }];
  if (!verdict) return say("Appliquer le groupe", rule.action);
  return [
    { text: `${verdicts[verdict].verb} ${subjectOf(rule)}`, isKey: true },
    ...(direction !== "out" || source || sport ? say("depuis", (source ? spokenAddress(source) : "partout") + (sport ? ` (port ${spokenPorts(sport)})` : "")) : []),
    ...(direction !== "in" || dest ? say("vers", dest ? spokenAddress(dest) : "partout") : []),
  ];
}
export const inWords = (rule: Rule): string => sentenceOf(rule).map(({ text }) => text).join(" ");
/** What the sentence leaves out. */
export const factsOf = ({ macro, iface, log, comment }: Rule): string[] => [macro && serviceNamed(macro).ports, iface, log && "Noté au journal", comment].filter((fact): fact is string => !!fact);

/** What gets through in one direction, reading the rules in the order Proxmox tries them. @property accepted what a rule lets through, each once @property rest what becomes of all that no rule is about */
export type Passage = { accepted: string[]; blocked: string[]; rest: Verdict };
/** Nothing stands in the way. */
export const freePassage: Passage = { accepted: [], blocked: [], rest: "ACCEPT" };
export const isFree = ({ accepted, blocked, rest }: Passage): boolean => rest === "ACCEPT" && !accepted.length && !blocked.length;

/** @param always who gets through without any rule */
export function passageOf(direction: Direction, { options, rules }: Firewall, always: string[] = []): Passage {
  const passage: Passage = { accepted: [...always], blocked: [], rest: verdictIn(options.get(direction === "in" ? wall.incomingPolicy : wall.outgoingPolicy)) ?? "DROP" };
  for (const rule of rules) {
    if (!rule.isOn || (rule.direction !== direction && rule.direction !== "group")) continue;
    const verdict = verdictOf(rule);
    // Its rules belong to the whole cluster, and only Proxmox knows them.
    if (!verdict) passage.accepted.push(`groupe ${rule.action}`);
    else if (isAboutEverything(rule)) return { ...passage, rest: verdict };
    else {
      // « le ping » and « tout TCP » in a sentence, `ping` and `TCP` in a list.
      const address = direction === "in" ? (rule.source ?? rule.dest) : (rule.dest ?? rule.source), isAboutPlace = !rule.macro && !rule.proto && address;
      // All that comes from somewhere, or goes there, goes by that name: « Tout sauf jeux ».
      const subject = isAboutPlace ? spokenAddress(address) : subjectOf(rule).replace(/^(le|la|tout) /, ""), list = verdict === "ACCEPT" ? passage.accepted : passage.blocked;
      if (!list.includes(subject)) list.push(subject);
    }
  }
  return passage;
}
/** All that has to be said in one line, naming so many services at most. */
export function summaryOf({ accepted, blocked, rest }: Passage, limit: number): string {
  const names = rest === "ACCEPT" ? blocked : accepted, others = names.length - limit;
  if (!names.length) return rest === "ACCEPT" ? "Tout" : "Rien";
  const summary = `${rest === "ACCEPT" ? "Tout sauf " : ""}${names.slice(0, limit).join(", ")}${others > 0 ? ` et ${others} ${others > 1 ? "autres" : "autre"}` : ""}`;
  return summary.charAt(0).toUpperCase() + summary.slice(1);
}
export const exceptionsIn = ({ accepted, blocked, rest }: Passage): number => (rest === "ACCEPT" ? blocked : accepted).length;

/** Nothing that starts outside gets in. */
export const isClosed = (firewall: Firewall): boolean => {
  const { accepted, rest } = passageOf("in", firewall);
  return firewall.options.get(wall.isOn) && rest !== "ACCEPT" && !accepted.length;
};
/** Rules that never decide anything, because one above them already decides for everything. */
export function idleRules({ rules }: Firewall): Set<number> {
  const decided = new Set<Direction>(), idle = new Set<number>();
  for (const rule of rules) {
    if (!rule.isOn || rule.direction === "group") continue;
    if (decided.has(rule.direction)) idle.add(rule.place);
    if (isAboutEverything(rule)) decided.add(rule.direction);
  }
  return idle;
}

/** What a group lets in, in a few words. */
export function groupSummary({ rules }: Group): string {
  const passage = passageOf("in", { ...noFirewall, rules });
  return passage.accepted.length ? summaryOf(passage, 4) : !rules.length ? "Vide" : rules.length === 1 ? "Une règle" : `${rules.length} règles`;
}

/** A new connection from somewhere, that rules are tried on. Nothing for what nobody can tell. @property port nothing for what has none, like a ping @property card what it comes in by, `net0` or `tailscale0` */
export type Arrival = { source?: Range | undefined; destination?: Range | undefined; transport: string; port?: number | undefined; card?: string | undefined };

/** What the names of addresses stand for, where a rule is written. */
export class AddressBook {
  /** Those of the machine the rule protects, empty for the server itself, and those of the whole server. */
  readonly own: Pick<Firewall, "aliases" | "sets">;
  readonly shared: Pick<Firewall, "aliases" | "sets">;

  constructor(own: Pick<Firewall, "aliases" | "sets"> = noFirewall, shared: Pick<Firewall, "aliases" | "sets"> = noFirewall) {
    [this.own, this.shared] = [own, shared];
  }

  /** Proxmox looks in the machine first, unless the name says where it is from: `guest/bureau`, `dc/bureau`. */
  #find<Found>(text: string, look: (names: Pick<Firewall, "aliases" | "sets">, name: string) => Found | undefined): Found | undefined {
    const name = text.split("/").at(-1)!;
    return (text.startsWith("dc/") ? undefined : look(this.own, name)) ?? (text.startsWith("guest/") ? undefined : look(this.shared, name));
  }
  alias = (text: string): Alias | undefined => this.#find(text, ({ aliases }, name) => aliases.find(alias => alias.name.toLowerCase() === name.toLowerCase()));
  set = (text: string): AddressSet | undefined => this.#find(text, ({ sets }, name) => sets.find(set => set.name === name));

  /** Whether an address is among those a rule speaks of: `192.168.1.0/24`, `10.0.0.1-10.0.0.9`, `dc/bureau`, `+maison`. */
  covers(text: string, address: Range): Guess {
    if (text.startsWith("+")) return this.#setCovers(this.set(text.slice(1)), address);
    if (isNamed(text)) {
      const alias = this.alias(text);
      return alias ? this.covers(alias.address, address) : guess.unsure;
    }
    return most(text.split(",").map(part => {
      const [first, last] = part.split("-").map(rangeIn);
      return !first || (part.includes("-") && !last) ? guess.unsure : surely(last ? isBetween(first, address, last) : contains(first, address));
    }), guess.unsure);
  }
  /** The narrowest entry that holds an address decides, which is how one is taken out of a network that is in. */
  #setCovers(set: AddressSet | undefined, address: Range): Guess {
    let narrowest: { length: number; isExcluded: boolean } | undefined;
    if (!set) return guess.unsure;
    for (const entry of set.entries) {
      const range = rangeIn(this.alias(entry.address)?.address ?? entry.address), length = range?.prefix ?? Number.POSITIVE_INFINITY;
      if (!range) return guess.unsure;
      if (contains(range, address) && length > (narrowest?.length ?? -1)) narrowest = { length, isExcluded: entry.isExcluded };
    }
    return surely(narrowest?.isExcluded === false);
  }

  /** A name as it is written here, whoever has written it: `bureau` for one of the machine, `dc/bureau` for one of the whole server. */
  spelled(text: string): string {
    if (!isNamed(text)) return text;
    const mark = text.startsWith("+") ? "+" : "", name = text.slice(mark.length).split("/").at(-1)!, isKnown = (scope: string) => !!(mark ? this.set(scope + name) : this.alias(scope + name));
    if (!text.startsWith(`${mark}dc/`) && isKnown("guest/")) return mark + name;
    return isKnown("dc/") ? `${mark}dc/${name}` : text;
  }
  /** The names a rule uses that nobody knows any more: without them it does nothing. */
  missingIn = ({ source, dest }: Rule): string[] => [source, dest].filter((text): text is string => !!text && isNamed(text) && !(text.startsWith("+") ? this.set(text.slice(1)) : this.alias(text))).map(spokenAddress);
}

const transports: Record<string, string> = { 1: "icmp", 6: "tcp", 17: "udp", 58: "icmpv6", "ipv6-icmp": "icmpv6" };
/** Whether a rule speaks of something that arrives. All it asks for has to be so. */
export function isAbout(rule: Rule, arrival: Arrival, book: AddressBook): Guess {
  const { macro, proto, dport, sport, iface } = rule;
  const matter = (): Guess => {
    if (macro) return serviceCovers(serviceNamed(macro), arrival.transport, arrival.port);
    if (!proto) return guess.yes;
    if ((transports[proto] ?? proto) !== (transports[arrival.transport] ?? arrival.transport)) return guess.no;
    return dport && arrival.port !== undefined ? portsCover(dport, arrival.port) : guess.yes;
  };
  const place = (text: string | undefined, address: Range | undefined): Guess[] => (text ? [address ? book.covers(text, address) : guess.unsure] : []);
  // Whoever knocks takes any port to start from.
  return least([matter(), ...place(rule.source, arrival.source), ...place(rule.dest, arrival.destination), ...(sport ? [guess.unsure] : []), ...(iface ? [arrival.card === undefined ? guess.unsure : surely(arrival.card === iface)] : [])]);
}
/** The rules that are on in one direction, those of a group in the place where it is inserted. Inserted for one card, a group only counts there. */
export const unfolded = (rules: Rule[], direction: Direction, groups: Group[]): Rule[] =>
  rules.filter(({ isOn }) => isOn).flatMap(rule => (rule.direction === "group" ? unfolded(groups.find(({ name }) => name === rule.action)?.rules ?? [], direction, []).map(inner => ({ ...inner, iface: rule.iface })) : rule.direction === direction ? [rule] : []));
/** The one that decided about something that arrived. Nothing when none did, or when nobody can tell which. */
export function deciderOf(rules: Rule[], arrival: Arrival, book: AddressBook): Rule | undefined {
  for (const rule of rules) {
    const answer = isAbout(rule, arrival, book);
    if (answer !== guess.no) return answer === guess.yes ? rule : undefined;
  }
  return undefined;
}
/** Whether it gets in. @param rest what becomes of what no rule is about */
export function letsIn(rules: Rule[], rest: Verdict, arrival: Arrival, book: AddressBook): Guess {
  let hope: Guess = guess.no;
  for (const rule of rules) {
    const answer = isAbout(rule, arrival, book), isAccepted = rule.action === "ACCEPT";
    if (answer === guess.yes) return isAccepted ? guess.yes : hope;
    if (answer === guess.unsure) hope = guess.unsure;
  }
  return rest === "ACCEPT" ? (hope === guess.unsure ? guess.unsure : guess.yes) : hope;
}

/** What rules are made of, where they are written. @property groups nothing in a group, which holds no other @property cards those of a machine, the interfaces of a host @property localNetwork `192.168.1.0/24` @property canForward whether a rule can be about what a host hands on from one network to another */
export type RuleContext = { services: Service[]; groups: Group[] | undefined; book: AddressBook; cards: { value: string; title: string }[]; localNetwork?: string | undefined; canForward?: boolean };

/** `service`: Proxmox knows the protocol and the ports. `own`: ports of one's own. `group`: rules of the whole cluster, inserted at this place. */
export type Matter = { is: "service"; name: string } | { is: "own" } | { is: "group" };
export type Transport = "tcp" | "udp" | "icmp" | "all" | "other";
/** A rule being written. Keeps all that has been typed, whatever is chosen in the end, and is a rule only once it makes sense. @property original what the editor does not show, and must not lose @property source nothing for anywhere, empty for somewhere that has still to be typed */
export type Draft = {
  isNew: boolean; original: Rule; direction: Exclude<Direction, "group">; verdict: Verdict; matter: Matter; transport: Transport; otherTransport: string;
  ports: string; sourcePorts: string; message: string; group: string; source: string | undefined; destination: string | undefined; card: string; log: string; comment: string;
};

const messengers = ["icmp", "icmpv6", "ipv6-icmp"];
export function draftOf(rule: Rule, isNew = false): Draft {
  const { direction, macro, proto, dport } = rule, verdict = verdictOf(rule), transport: Transport = !proto ? "all" : proto === "tcp" || proto === "udp" || proto === "icmp" ? proto : "other", hasMessages = messengers.includes(proto ?? "");
  return {
    isNew, original: rule, direction: direction === "group" ? "in" : direction, verdict: verdict ?? "ACCEPT", matter: direction === "group" ? { is: "group" } : macro ? { is: "service", name: macro } : { is: "own" },
    transport: macro || direction === "group" ? "tcp" : transport, otherTransport: transport === "other" ? proto! : "",
    // Older rules have the kind of message where others have their ports.
    message: hasMessages ? (rule["icmp-type"] ?? dport ?? "") : "", ports: hasMessages ? "" : (dport ?? ""), sourcePorts: rule.sport ?? "", group: direction === "group" ? rule.action : "",
    source: rule.source, destination: rule.dest, card: rule.iface ?? "", log: rule.log ?? "", comment: rule.comment ?? "",
  };
}
export const newDraft = (matter: Matter = { is: "service", name: "SSH" }): Draft => ({ ...draftOf(newRule({ macro: "SSH" }), true), matter });

const transportName = ({ transport, otherTransport }: Draft) => (transport === "all" ? undefined : transport === "other" ? otherTransport.trim().toLowerCase() : transport);
export const hasPorts = (draft: Draft): boolean => draft.matter.is === "own" && arePortsUsed(transportName(draft));
/** ICMP has kinds of messages instead. */
export const hasMessages = (draft: Draft): boolean => draft.matter.is === "own" && messengers.includes(transportName(draft) ?? "");

/** The rule as typed so far, to say it in words. */
export function sketchOf(draft: Draft): Rule {
  const { original, matter, direction, verdict, source, destination } = draft, filled = (text: string | undefined) => text || undefined;
  const bare: Rule = { place: draft.isNew ? 0 : original.place, isOn: original.isOn, direction, action: verdict, iface: filled(draft.card), log: filled(draft.log), comment: filled(draft.comment) };
  if (matter.is === "group") return { ...bare, direction: "group", action: draft.group, log: undefined };
  const placed = { ...bare, source: source === "" ? "…" : source, dest: destination === "" ? "…" : destination };
  if (matter.is === "service") return { ...placed, macro: matter.name };
  return { ...placed, proto: filled(transportName(draft)), ...(hasMessages(draft) ? { "icmp-type": filled(draft.message) } : {}), ...(hasPorts(draft) ? { sport: filled(draft.sourcePorts), dport: filled(draft.ports) } : {}) };
}
export function checkedTransport(draft: Draft): string {
  const name = transportName(draft) ?? "";
  if (/^\d+$/.test(name) ? Number(name) > 255 : !/^[a-z][a-z0-9.-]+$/.test(name)) throw new Flaw("Un nom comme gre, ou un numéro de 0 à 255");
  return name;
}
/** Nothing as long as Proxmox would turn something down. */
export function ruleIn(draft: Draft): Rule | undefined {
  const rule = sketchOf(draft), { matter, source, destination } = draft;
  try {
    if (matter.is === "group") return { ...rule, action: checkedName(draft.group, [], 18) };
    if (matter.is === "own" && draft.transport === "other") rule.proto = checkedTransport(draft);
    if (hasPorts(draft)) [rule.sport, rule.dport] = [portsInRule(draft.sourcePorts) || undefined, portsInRule(draft.ports) || undefined];
    return { ...rule, source: source === undefined ? undefined : addressInRule(source), dest: destination === undefined ? undefined : addressInRule(destination) };
  } catch (error) {
    if (error instanceof Flaw) return undefined;
    throw error;
  }
}
/** The other way round, what came from somewhere goes there. */
export function turned(draft: Draft, direction: Draft["direction"]): Draft {
  const isSwapped = (draft.direction === "out") !== (direction === "out");
  // Proxmox only drops what it hands on: nobody would hear of a refusal.
  return { ...draft, direction, verdict: direction === "forward" && draft.verdict === "REJECT" ? "DROP" : draft.verdict, ...(isSwapped ? { source: draft.destination, destination: draft.source } : {}) };
}

/** How much of what happens goes to the journal. Proxmox writes the same thing at every level: the name is for those who sort it later. */
export const logLevels = [["info", "Information (info)"], ["notice", "Remarque (notice)"], ["warning", "Avertissement (warning)"], ["err", "Erreur (err)"], ["crit", "Critique (crit)"], ["alert", "Alerte (alert)"], ["emerg", "Urgence (emerg)"], ["debug", "Débogage (debug)"]].map(([value, title]) => ({ value: value!, title: title! }));
const messages4 = "network-unreachable host-unreachable protocol-unreachable port-unreachable fragmentation-needed source-route-failed network-unknown host-unknown network-prohibited host-prohibited TOS-network-unreachable TOS-host-unreachable communication-prohibited host-precedence-violation precedence-cutoff source-quench redirect network-redirect host-redirect TOS-network-redirect TOS-host-redirect router-advertisement router-solicitation ttl-zero-during-transit ttl-zero-during-reassembly parameter-problem ip-header-bad required-option-missing timestamp-request timestamp-reply address-mask-request address-mask-reply";
const messages6 = "no-route communication-prohibited beyond-scope address-unreachable port-unreachable failed-policy reject-route packet-too-big ttl-zero-during-transit ttl-zero-during-reassembly parameter-problem bad-header unknown-header-type unknown-option router-solicitation router-advertisement neighbor-solicitation neighbor-advertisement redirect";
/** The messages of ICMP, as Proxmox names them. People know a few of them. */
export const messageKinds = (isVersion6: boolean): { value: string; title: string }[] => [
  { value: "", title: "Tous les messages" }, { value: "echo-request", title: "Ping (echo-request)" }, { value: "echo-reply", title: "Réponse au ping (echo-reply)" }, { value: "destination-unreachable", title: "Injoignable (destination-unreachable)" },
  { value: "time-exceeded", title: "Délai dépassé (time-exceeded)" }, ...(isVersion6 ? messages6 : messages4).split(" ").map(name => ({ value: name, title: name })),
];

/** @param name `bureau`, or `+maison` for a set, without what Proxmox adds to a name of this machine */
export const rulesUsing = ({ rules }: Pick<Firewall, "rules">, name: string): Rule[] => rules.filter(({ source, dest }) => [source, dest].some(text => text?.replace("guest/", "").toLowerCase() === name.toLowerCase()));
