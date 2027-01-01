import * as v from "valibot";
import type { RootStep } from "../../bridge.ts";
import { type Api, bySession } from "./api.ts";
import { Refused } from "./line.ts";
import { Challenge, Ticket, totp } from "./ticket.ts";

const patience = 15 * 60_000;

/**
 * Root's own way into a server, for the few things Proxmox never lets a token do. It opens with his password, like `sudo`, and closes by itself.
 * The password makes a ticket and is forgotten. The ticket is only held here, and only serves for the calls that were refused without it.
 */
export class Root {
  readonly #api: Api;
  #pass: { api: Api; until: number } | undefined;
  #challenge: string | undefined;

  constructor(api: Api) {
    this.#api = api;
  }

  /** Nothing has been done yet when Proxmox keeps something for root: the same can be asked again, by him this time. */
  async letIn<Value>(ask: (as: Api) => Promise<Value>): Promise<Value> {
    try {
      return await ask(this.#api);
    } catch (error) {
      if (!(error instanceof Refused) || error.refusal.kind !== "rootOnly" || !this.#pass || this.#pass.until < Date.now()) throw error;
      this.#pass.until = Date.now() + patience;
      return ask(this.#pass.api);
    }
  }

  /** For what a token would be let into without being root. */
  only<Value>(reason: string, ask: (as: Api) => Promise<Value>): Promise<Value> {
    let isAsked = false;
    return this.letIn(as => {
      if (isAsked) return ask(as);
      isAsked = true;
      throw new Refused({ kind: "rootOnly", message: reason });
    });
  }

  enter(password: string): Promise<RootStep> {
    return this.#try({ username: "root@pam", password });
  }

  confirm(code: string): Promise<RootStep> {
    return this.#try({ username: "root@pam", "tfa-challenge": this.#challenge ?? "", password: totp(code) });
  }

  leave(): void {
    this.#pass = undefined;
    this.#challenge = undefined;
  }

  async #try(parameters: Record<string, string>): Promise<RootStep> {
    try {
      const answer = await this.#api.as({}).call("POST", ["access", "ticket"], parameters);
      if (v.is(Challenge, answer)) {
        this.#challenge = answer.ticket;
        return { kind: "code" };
      }
      const { ticket, CSRFPreventionToken } = v.parse(Ticket, answer);
      this.#pass = { api: this.#api.as(bySession(ticket, CSRFPreventionToken)), until: Date.now() + patience };
      this.#challenge = undefined;
      return { kind: "in" };
    } catch (error) {
      if (error instanceof Refused) return { kind: "refused", refusal: error.refusal };
      throw error;
    }
  }
}
