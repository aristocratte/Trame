import { spokenList } from "../../firewall/address.ts";
import { rulesUsing } from "../../firewall/rules.ts";
import { type Firewall, noFirewall } from "../../proxmox/firewall.ts";
import { type HostWall, rulesOf } from "./wall.ts";

type User = { name: string; firewall: Pick<Firewall, "rules" | "aliases" | "sets"> };
const knows = ({ aliases, sets }: User["firewall"], name: string) => (name.startsWith("+") ? sets.some(set => `+${set.name}` === name) : aliases.some(alias => alias.name.toLowerCase() === name.toLowerCase()));

/** Who uses what the whole server shares: its groups, and the names it gives to addresses. @param isWhole whether every machine has said what it uses */
export class SharedUses {
  /** Those whose rules may use them: `home-lab`, `le groupe web`. */
  readonly #users: User[];
  readonly #sets: Firewall["sets"];
  readonly #isWhole: boolean;

  constructor(host: string, wall: HostWall, guests: User[], isWhole: boolean) {
    this.#users = [{ name: host, firewall: { ...noFirewall, rules: rulesOf(wall) } }, ...wall.groups.map(({ name, rules }) => ({ name: `le groupe ${name}`, firewall: { ...noFirewall, rules } })), ...guests];
    [this.#sets, this.#isWhole] = [wall.whole.sets, isWhole];
  }

  ofGroup = (name: string): string[] => this.#users.filter(({ firewall }) => firewall.rules.some(({ direction, action }) => direction === "group" && action === name)).map(({ name }) => name);
  /** @param name `bureau`, or `+maison` for a set */
  ofName(name: string): string[] {
    const scoped = name.startsWith("+") ? `+dc/${name.slice(1)}` : `dc/${name}`;
    return [
      // A set can hold an alias.
      ...this.#sets.filter(({ entries }) => entries.some(({ address }) => address === name || address === scoped)).map(({ name }) => `l’ensemble ${name}`),
      // A name of its own comes before that of the server.
      ...this.#users.filter(({ firewall }) => rulesUsing(firewall, scoped).length > 0 || (!knows(firewall, name) && rulesUsing(firewall, name).length > 0)).map(({ name }) => name),
    ];
  }
  /** What becomes of them without it. Nothing when nobody uses it. */
  warning(users: string[]): string | undefined {
    if (users.length) return `Il sert ${placeOf(users)}\u00A0: ces règles n’auront plus d’effet.`;
    return this.#isWhole ? undefined : "Toutes les machines n’ont pas encore dit si elles s’en servent.";
  }
}
/** « dans home-lab et le groupe web ». Nothing when nobody uses it. */
export const placeOf = (users: string[]): string | undefined => (users.length ? `dans ${spokenList(users)}` : undefined);
