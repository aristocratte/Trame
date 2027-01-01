import type { Ends } from "../../../bridge.ts";
import { contains, type Guess, guess, type Range, rangeIn } from "../../firewall/address.ts";
import { FirewallDesk, type Watch } from "../../firewall/desk.ts";
import { pathOf } from "../../proxmox/calls.ts";
import type { Machine } from "../../proxmox/cluster.ts";
import { cardsOf } from "../../proxmox/configuration/cards.ts";
import { changed, changeFirewall, type Firewall, type Group, raiseFirewall, type Raising, readingFirewall, readingGroups, readingHostAddresses, type Rule, wall } from "../../proxmox/firewall.ts";
import { readSetup } from "../../proxmox/setup.ts";
import { attempt } from "../../servers/link.ts";
import { explain } from "../../servers/refusal.ts";
import type { Session } from "../../servers/session.ts";
import { Store } from "../../store.ts";
import { advisedOpening, type Doorstep, doorstepOf, type HostWall, type Opening, openness, ruleFor } from "./wall.ts";

/** A machine, and what its own firewall lets in. @property isFiltered its firewall is on, and one of its cards is behind it */
export type Guest = { machine: Machine; firewall: Firewall; isFiltered: boolean };
type Around = {
  groups: Group[];
  guests: Guest[];
  /** Until every machine has answered, nobody can say who uses what. */
  knowsEveryGuest: boolean;
  /** What is being done that takes a moment. */
  work: string | undefined;
  /** What was just refused, or why the firewall is not up although it was asked for. */
  setback: string | undefined;
  ends: Ends | undefined;
  /** Those the hosts go by. */
  addresses: Record<string, string>;
};

const setbackOf = (raising: Raising): string | undefined =>
  raising.is === "shutUsOut" ? "Le serveur ne répondait plus à cet ordinateur\u00A0: le pare-feu s’est éteint de lui-même."
  : raising.is === "unwatched" ? `Le service pve-firewall est arrêté sur ${raising.node}\u00A0: sans lui, rien ne rouvrirait la porte. Le pare-feu est resté éteint.` : undefined;

/** The firewall of the whole server and that of one of its hosts, watched so that nobody shuts himself out. */
export class ServerFirewallDesk {
  /** Of every host, with the names and the groups all rules can use. */
  readonly whole: FirewallDesk;
  readonly own: FirewallDesk;
  /** Also tells when the rules of a group change. */
  readonly around = new Store<Around>({ groups: [], guests: [], knowsEveryGuest: false, work: undefined, setback: undefined, ends: undefined, addresses: {} });
  readonly #groups = new Map<string, FirewallDesk>();
  readonly #session: Session;
  readonly #node: string;

  constructor(session: Session, node: string) {
    [this.#session, this.#node] = [session, node];
    this.whole = new FirewallDesk({ is: "server" }, session.link, this.#watch(whole => this.wall({ whole })));
    this.own = new FirewallDesk({ is: "host", node }, session.link, { ...this.#watch(own => this.wall({ own })), doorElsewhere: own => this.#commonDoor(own) });
  }

  #learn(news: Partial<Around>): void {
    this.around.set({ ...this.around.get(), ...news });
  }

  async load(): Promise<void> {
    const { link } = this.#session, learn = async <Value>(ask: () => Promise<Value>, news: (value: Value) => Partial<Around>) => { const answer = await attempt(ask); if ("value" in answer) this.#learn(news(answer.value)); };
    await Promise.all([
      this.whole.value.load(), this.own.value.load(), ...[...this.#groups.values()].map(desk => desk.value.load()), learn(() => readingGroups(link), groups => ({ groups })), learn(() => readingHostAddresses(link), addresses => ({ addresses })),
      link.knock().then(ends => ends && this.#learn({ ends })), this.#loadGuests(),
    ]);
  }
  /** Those that have a firewall that counts, and those whose rules use what the server shares. */
  async #loadGuests(): Promise<void> {
    const { link } = this.#session, machines = this.#session.known.get().cluster?.machines ?? [];
    const found = await Promise.all(machines.map(async (machine): Promise<Guest | undefined> => {
      const answer = await attempt(() => readingFirewall(link, { is: "machine", machine }));
      if ("refusal" in answer) return undefined;
      const isOn = answer.value.options.get(wall.isOn), setup = isOn ? await attempt(() => link.get([...pathOf(machine), "pending"], readSetup)) : undefined;
      return { machine, firewall: answer.value, isFiltered: setup && "value" in setup ? cardsOf(setup.value.current, machine.kind).some(({ hasFirewall }) => hasFirewall) : isOn };
    }));
    const guests = found.filter(guest => guest !== undefined).sort((a, b) => a.machine.id - b.machine.id);
    this.#learn({ guests, knowsEveryGuest: guests.length === machines.length });
  }

  // What stands in front of the host

  /** As it is, or as it would be with something else in place of one of its parts. */
  wall = (instead: Partial<HostWall> = {}): HostWall => ({ whole: this.whole.firewall, own: this.own.firewall, groups: this.groups, localNetwork: this.#localNetwork, ...instead });
  get doorstep(): Doorstep {
    return doorstepOf(this.around.get().ends, this.#localNetwork);
  }
  /** Whether a new connection from this computer would get to the pages of the server. */
  openness = (wall: HostWall): Guess => openness(wall, this.doorstep);
  /** That of the card that holds the address the host goes by, as Proxmox finds it. */
  get #localNetwork(): Range | undefined {
    const networks = (this.#session.known.get().offers[this.#node]?.bridges ?? []).flatMap(({ address }) => rangeIn(address ?? "") ?? []), own = rangeIn(this.around.get().addresses[this.#node] ?? "");
    return own ? networks.find(network => contains(network, own)) : networks[0];
  }
  /** @param wallWith what stands there with something else in place of what is watched */
  #watch = (wallWith: (firewall: Firewall) => HostWall): Watch => ({ openness: firewall => this.openness(wallWith(firewall)), rescue: firewall => this.#doorIn(wallWith(firewall)) });
  #doorIn = (wall: HostWall): Rule | undefined => ruleFor(advisedOpening(wall, this.doorstep));
  /** The door of this computer is written for all the hosts, unless a rule of this one stands in front of it. */
  #commonDoor(own: Firewall): (() => Promise<boolean>) | undefined {
    const rule = this.#doorIn(this.wall({ own }));
    if (!rule || this.openness(this.wall({ own, whole: changed(this.whole.firewall, { is: "addRule", rule }) })) !== guess.yes) return undefined;
    return () => this.whole.value.ask([{ is: "addRule", rule }]);
  }

  // Groups

  /** With the changes that are on their way. */
  get groups(): Group[] {
    return this.around.get().groups.map(group => ({ ...group, rules: this.#groups.get(group.name)?.value.value?.rules ?? group.rules }));
  }
  /** The rules of a group, made ready to be changed. */
  group(name: string): FirewallDesk {
    const known = this.#groups.get(name);
    if (known) return known;
    const desk = new FirewallDesk({ is: "group", name }, this.#session.link, this.#watch(({ rules }) => this.wall({ groups: this.groups.map(group => (group.name === name ? { ...group, rules } : group)) })));
    this.#groups.set(name, desk);
    desk.value.state.watch(() => this.#learn({}));
    void desk.value.load();
    return desk;
  }
  /** Whether this computer only comes in thanks to it. */
  isDoor = (name: string): boolean => this.openness(this.wall({ groups: this.groups.filter(group => group.name !== name) })) < this.openness(this.wall());

  dismissSetback = (): void => this.#learn({ setback: undefined });
  /** For what is done at once and shows once it has been read again. */
  async ask(request: () => Promise<unknown>): Promise<void> {
    const answer = await attempt(request);
    this.#groups.clear();
    this.#learn({ setback: "refusal" in answer ? explain(answer.refusal) : undefined });
    await this.load();
  }

  // The switch of everything

  /** Whether Proxmox takes it down again by itself after a minute. The firewall made with nftables does not. */
  get canRehearse(): boolean {
    return !this.own.firewall.options.get(wall.usesNftables);
  }
  /** Up for a minute first: Proxmox takes it down again by itself unless this computer has come in by then. */
  async raise(opening: Opening, filtersHosts: boolean): Promise<void> {
    if (this.around.get().work) return;
    const { link } = this.#session, nodes = this.#session.known.get().cluster?.nodes.filter(({ load }) => load).map(({ id }) => id) ?? [this.#node], rule = ruleFor(opening);
    this.#learn({ work: "Essai du pare-feu", setback: undefined });
    const answer = await attempt(async () => {
      // Before it goes up, so that the door is never shut.
      if (this.own.firewall.options.get(wall.isHostFiltered) !== filtersHosts) for (const node of nodes) await changeFirewall(link, { is: "host", node }, this.own.setting(wall.isHostFiltered, filtersHosts), {});
      if (filtersHosts && rule) await changeFirewall(link, { is: "server" }, { is: "addRule", rule }, {});
      return raiseFirewall(link, nodes, this.canRehearse);
    });
    this.#learn({ work: undefined, setback: "refusal" in answer ? explain(answer.refusal) : setbackOf(answer.value) });
    await this.load();
  }
}
