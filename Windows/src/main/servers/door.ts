import * as v from "valibot";
import type { Realm, SignIn, SignInStep } from "../../bridge.ts";
import { type Address, displayName, parseAddress } from "./address.ts";
import { Api, bySession, byToken } from "./api.ts";
import { type Computer, tokenName } from "./computer.ts";
import type { Library } from "./library.ts";
import { Line, Refused, type Trust, trustIn } from "./line.ts";
import { Challenge, Ticket, totp } from "./ticket.ts";

const usualRealms: Realm[] = [{ id: "pam", name: "Linux PAM" }, { id: "pve", name: "Proxmox VE" }];

const Domains = v.array(v.object({ realm: v.string(), comment: v.optional(v.string()) }));
const Tokens = v.array(v.object({ tokenid: v.string() }));
const NewToken = v.object({ "full-tokenid": v.string(), value: v.string() });
const Nodes = v.array(v.object({ node: v.string() }));

/** A server whose certificate has been accepted, and somebody on the way in. */
type Visit = { address: Address; trust: Trust; api: Api; certificateName?: string; /** The server of the list it is for, when it is there already. */ again: string | undefined };

/** The way into a server that is not in the list yet, or that no longer lets this computer in: one form, and what may have to be answered after it. */
export class Door {
  readonly #library: Library;
  readonly #computer: Computer;
  /** Waiting for the six digits. */
  readonly #attempts = new Map<string, { visit: Visit; user: string; ticket: string }>();

  constructor(library: Library, computer: Computer) {
    this.#library = library;
    this.#computer = computer;
  }

  async signIn(form: SignIn): Promise<SignInStep> {
    const address = parseAddress(form.address);
    if (!address) return { kind: "flaw", field: "address", message: "Il faut une adresse IP entière, un nom ou un lien." };
    const known = this.#library.at(address);
    if (known && known.id !== form.again) return { kind: "known", server: known };
    if (!this.#library.isReady) return { kind: "refused", refusal: { kind: "rejected", message: "Cet ordinateur ne peut rien garder en lieu sûr : ouvrez une session Windows avec un mot de passe ou un code." } };

    return this.#told(async () => {
      const { certificate, realms } = await look(address);
      if (!certificate.isVouchedFor && certificate.fingerprint !== form.accepted) return { kind: "certificate", certificate, address: displayName(address), realms };
      if (!realms.some(realm => realm.id === form.realm)) return { kind: "flaw", field: "user", message: `Ce serveur n’a pas le royaume « ${form.realm} ».`, realms };
      const user = accountName(form.user, form.realm, realms);
      if (!user) return { kind: "flaw", field: "user", message: "Proxmox n’accepte pas ce nom de compte.", realms };

      const trust = trustIn(certificate);
      const visit: Visit = { address, trust, api: new Api(new Line(address, trust)), again: form.again, ...(certificate.commonName ? { certificateName: certificate.commonName } : {}) };
      const answer = await visit.api.call("POST", ["access", "ticket"], { username: user, password: form.password });
      if (!v.is(Challenge, answer)) return this.#settle(visit, v.parse(Ticket, answer));
      const attempt = crypto.randomUUID();
      this.#attempts.clear();
      this.#attempts.set(attempt, { visit, user: answer.username, ticket: answer.ticket });
      return { kind: "code", attempt };
    });
  }

  async confirm(attempt: string, code: string): Promise<SignInStep> {
    const waiting = this.#attempts.get(attempt);
    if (!waiting) return { kind: "refused", refusal: { kind: "signIn" } };
    const { visit, user, ticket } = waiting;
    return this.#told(async () => {
      const answer = await visit.api.call("POST", ["access", "ticket"], { username: user, "tfa-challenge": ticket, password: totp(code) });
      this.#attempts.delete(attempt);
      return this.#settle(visit, v.parse(Ticket, answer));
    });
  }

  /** Trades the session for a token of this computer: the password never has to be kept. */
  async #settle(visit: Visit, session: v.InferOutput<typeof Ticket>): Promise<SignInStep> {
    const api = visit.api.as(bySession(session.ticket, session.CSRFPreventionToken));
    const tokens = ["access", "users", session.username, "token"], name = tokenName(this.#computer, session.username);
    // Proxmox shows a secret only once: one that is there already cannot be used again.
    const existing = v.parse(Tokens, await api.call("GET", tokens));
    if (existing.some(token => token.tokenid === name)) await api.call("DELETE", [...tokens, name]);
    const made = v.parse(NewToken, await api.call("POST", [...tokens, name], { privsep: "0", comment: `Trame sur ${this.#computer.name}` }));

    const token = { id: made["full-tokenid"], secret: made.value };
    const server = await this.#library.keep({ name: await hostName(visit, token), address: visit.address, trust: visit.trust, token }, visit.again);
    visit.api.close();
    return { kind: "in", server };
  }

  async #told(go: () => Promise<SignInStep>): Promise<SignInStep> {
    try {
      return await go();
    } catch (error) {
      if (error instanceof Refused) return { kind: "refused", refusal: error.refusal };
      if (v.isValiError(error)) return { kind: "refused", refusal: { kind: "rejected", message: "Réponse inattendue de Proxmox." } };
      throw error;
    }
  }
}

/** What a server shows to anybody: its certificate and its realms. Nothing secret is sent. */
async function look(address: Address): Promise<{ certificate: NonNullable<Line["presented"]>; realms: Realm[] }> {
  const line = new Line(address, "look");
  try {
    const domains = v.safeParse(Domains, await new Api(line).call("GET", ["access", "domains"]));
    if (!domains.success || !line.presented) throw new Refused({ kind: "stranger" });
    const rank = (id: string) => usualRealms.findIndex(realm => realm.id === id) + 1 || 3;
    const realms = domains.output
      .map(({ realm, comment }) => usualRealms.find(usual => usual.id === realm) ?? { id: realm, name: comment || realm })
      .sort((a, b) => rank(a.id) - rank(b.id) || a.id.localeCompare(b.id));
    return { certificate: line.presented, realms: realms.length ? realms : usualRealms };
  } finally {
    line.close();
  }
}

/** `root` in the realm that is chosen, or `root@pam` the way Proxmox writes it. A directory account can hold an `@` of its own. */
function accountName(typed: string, chosen: string, realms: Realm[]): string | undefined {
  let name = typed.trim(), realm = chosen;
  const at = name.lastIndexOf("@"), written = at < 0 ? undefined : realms.find(({ id }) => id === name.slice(at + 1));
  if (written) [name, realm] = [name.slice(0, at), written.id];
  return name && !/[\s:/]/.test(name) && `${name}@${realm}`.length <= 64 ? `${name}@${realm}` : undefined;
}

/** That of its host. A cluster has several: the one in the certificate is the one that answers. */
async function hostName(visit: Visit, token: { id: string; secret: string }): Promise<string> {
  const nodes = v.safeParse(Nodes, await visit.api.as(byToken(token.id, token.secret)).call("GET", ["nodes"]).catch(() => []));
  const alone = nodes.success && nodes.output.length === 1 ? nodes.output[0]?.node : undefined;
  return alone ?? firstWord(visit.certificateName) ?? firstWord(visit.address.host) ?? visit.address.host;
}

/** `pve` in `pve.maison.lan`. An address made of numbers has none. */
function firstWord(host: string | undefined): string | undefined {
  const word = host?.split(".")[0];
  return word && /[a-z]/i.test(word) && !word.includes(":") && word !== "*" ? word : undefined;
}
