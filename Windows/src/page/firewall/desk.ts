import type { Setting } from "../proxmox/configuration/configuration.ts";
import { changed, changeFirewall, type Firewall, noFirewall, optionsChange, type Place, readingFirewall, type Rule, type WallChange } from "../proxmox/firewall.ts";
import { type Link, Unread } from "../servers/link.ts";
import { type ServerState, ServerValue } from "../servers/value.ts";
import { Store } from "../store.ts";
import { type Guess, surely } from "./address.ts";
import { isClosed } from "./rules.ts";

/** What keeps people from shutting a door behind them. */
export type Watch = {
  /** Whether those who are watched over still get in. */
  openness: (firewall: Firewall) => Guess;
  /** The rule that would leave them a door in a firewall that shuts them out. */
  rescue: (firewall: Firewall) => Rule | undefined;
  /** Opens that door in another list, where it belongs more, and says whether it is open. Nothing when it has to be in this one. */
  doorElsewhere?: (firewall: Firewall) => (() => Promise<boolean>) | undefined;
};
/** Something that would shut the door, until the person has said yes. @property letIn does it, and leaves a door open: nothing when that would come down to doing nothing */
export type Closing = { letIn: (() => void) | undefined; proceed: () => void };

/** Somebody else was faster: the change might reach the neighbour of the rule it is meant for. */
const overtaken = () => new Unread({ kind: "rejected", message: "Quelqu’un d’autre vient de changer ce pare-feu. Votre modification n’a pas été faite, et voici les règles à jour." });
/** Whether it is about a rule that is there: Proxmox knows it by its place alone. */
const countsOnPlaces = ({ is }: WallChange) => is === "replaceRule" || is === "moveRule" || is === "removeRule";
/** The same, once a rule has been put above all the others. */
const underOneMore = (change: WallChange): WallChange =>
  change.is === "replaceRule" ? { ...change, rule: { ...change.rule, place: change.rule.place + 1 } } : change.is === "moveRule" ? { ...change, from: change.from + 1, to: change.to + 1 } : change.is === "removeRule" ? { ...change, place: change.place + 1 } : change;
const after = (firewall: Firewall, changes: WallChange[]) => changes.reduce(changed, firewall);
/** What is filtered: rules that are off, and the places of the others, count for nothing. */
const gist = ({ options, rules }: Firewall) => JSON.stringify([options.options, rules.filter(({ isOn }) => isOn).map(rule => ({ ...rule, place: 0 }))]);

/** One firewall on show, and what is being asked of it. */
export class FirewallDesk {
  readonly value: ServerValue<Firewall, WallChange>;
  readonly closing = new Store<Closing | undefined>(undefined);
  readonly place: Place;
  watch: Watch;

  constructor(place: Place, link: Link, watch: Watch = { openness: firewall => surely(!isClosed(firewall)), rescue: () => undefined }) {
    [this.place, this.watch] = [place, watch];
    this.value = new ServerValue<Firewall, WallChange>({
      read: () => readingFirewall(link, place),
      send: async (change, base, latest) => {
        // Asked while another change was on its way. The digests are newer than what was on screen then, and would let it through.
        if (countsOnPlaces(change) && JSON.stringify(base.rules) !== JSON.stringify(latest.rules)) throw overtaken();
        try {
          await changeFirewall(link, place, change, latest.digests);
        } catch (error) {
          if (error instanceof Unread && error.message.includes("detected modified configuration")) throw overtaken();
          throw error;
        }
      },
      apply: changed,
    });
  }

  /** As it will be once the server has answered. */
  get firewall(): Firewall {
    return this.value.value ?? noFirewall;
  }
  readonly in = (state: ServerState<Firewall, WallChange>): Firewall => this.value.in(state) ?? noFirewall;

  /** Does it at once, unless it shuts the door: that is asked first. */
  ask(changes: WallChange[]): void {
    const proceed = () => void this.value.ask(changes);
    if (!this.shutsTheDoor(changes)) return proceed();
    const elsewhere = this.watch.doorElsewhere?.(after(this.firewall, changes)), way = this.#leavingADoor(changes);
    this.closing.set({ proceed, letIn: elsewhere ? () => void elsewhere().then(isOpen => isOpen && proceed()) : way && (() => void this.value.ask(way)) });
  }
  set<Value>(setting: Setting<Value>, value: Value): void {
    this.ask([this.setting(setting, value)]);
  }
  /** The change that gives an option another value. */
  setting = <Value>(setting: Setting<Value>, value: Value): WallChange => optionsChange(this.firewall.options, this.firewall.options.with(setting, value));
  shutsTheDoor = (changes: WallChange[]): boolean => this.watch.openness(after(this.firewall, changes)) < this.watch.openness(this.firewall);

  /** The same with a door in front, in an order that never shuts it. Nothing when that would be no help, or would come down to doing nothing. */
  #leavingADoor(changes: WallChange[]): WallChange[] | undefined {
    const { firewall } = this, door = this.watch.rescue(after(firewall, changes)), [first] = changes;
    if (!door) return undefined;
    const ways: WallChange[][] = [[{ is: "addRule", rule: door }, ...changes.map(underOneMore)]];
    // A new rule goes above all the others, the door included: it waits, off, until the door is above it.
    if (first?.is === "addRule" && changes.length === 1) ways.push([{ is: "addRule", rule: { ...first.rule, isOn: false } }, { is: "addRule", rule: door }, { is: "replaceRule", rule: { ...first.rule, place: 1, isOn: true } }]);
    return ways.find(way => {
      const next = after(firewall, way);
      return this.watch.openness(next) >= this.watch.openness(firewall) && gist(next) !== gist(firewall);
    });
  }

  /** For what would shut the door without being a change of this firewall. */
  warn(shuts: boolean, proceed: () => void): void {
    const rule = this.watch.rescue(this.firewall);
    if (!shuts) return proceed();
    // First, so that the door is never shut.
    this.closing.set({ proceed, letIn: rule && (() => { void this.value.ask([{ is: "addRule", rule }]); proceed(); }) });
  }
}
