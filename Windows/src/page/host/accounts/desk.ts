import { type Accounts, type AccountsChange, applied, changeAccounts, createToken, type Grant, type Holder, isSameHolder, lockoutBy, readingAccounts, renewToken, type Secret, type Token, tokenHolder } from "../../proxmox/accounts.ts";
import { logOf } from "../../proxmox/calls.ts";
import { addCodes, type Guarded, makeRecoveryCodes, readingFactors } from "../../proxmox/factors.ts";
import { type Pool, readingPools } from "../../proxmox/pools.ts";
import { type RealmDefinition, type RealmSync, readingRealms, readSyncReport, type SyncReport, syncRealm } from "../../proxmox/realms.ts";
import { type Reading, reading, valueOf } from "../../machines/file.ts";
import { attempt, Unread } from "../../servers/link.ts";
import { explain } from "../../servers/refusal.ts";
import type { Session } from "../../servers/session.ts";
import { ServerValue } from "../../servers/value.ts";
import { Store } from "../../store.ts";
import { withDe } from "../../words/french.ts";
import { type AccountDraft, type FactorDraft, type GrantDraft, type GroupDraft, type PoolDraft, type RealmDraft, type RoleDraft, type TokenDraft, tokenGrants } from "./drafts.ts";
import { isOver, lockoutWords, now } from "./words.ts";

/** Something that cannot be undone, for which a name is typed. */
export type Loss = { title: string; consequence: string; name: string; confirmation: string; perform: () => void };
/** What can be open over the page. Each holds what was typed in it. @property secret the only place where one is ever kept: it goes with the sheet @property lost where it was to have a right, and has none */
export type AccountsSheet =
  | { is: "account"; draft: AccountDraft } | { is: "password"; user: string } | { is: "token"; draft: TokenDraft } | { is: "secret"; secret: Secret; lost: Grant[] } | { is: "grant"; draft: GrantDraft } | { is: "group"; draft: GroupDraft } | { is: "pool"; draft: PoolDraft }
  | { is: "role"; draft: RoleDraft } | { is: "realm"; draft: RealmDraft } | { is: "sync"; realm: RealmDefinition } | { is: "factor"; draft: FactorDraft } | { is: "recovery"; codes: string[]; user: string } | { is: "loss"; loss: Loss };

type Around = {
  pools: Reading<Pool[]>;
  realms: Reading<RealmDefinition[]>;
  guarded: Reading<Guarded[]>;
  /** What takes a while: « Synchronisation de maison » */
  work: string | undefined;
  /** @property sheet where it can be corrected, with all that was typed. Nothing when a part of it is done already */
  refusal: { reason: string; sheet?: AccountsSheet | undefined } | undefined;
  sheet: AccountsSheet | undefined;
};

/** Who may enter the server and do what, and what is being changed in it. */
export class AccountsDesk {
  readonly accounts: ServerValue<Accounts, AccountsChange>;
  readonly around = new Store<Around>({ pools: undefined, realms: undefined, guarded: undefined, work: undefined, refusal: undefined, sheet: undefined });
  /** What the app itself enters with. */
  readonly own: Holder;
  readonly #session: Session;
  /** When the tokens turned off from here were to end. */
  readonly #earlierEnds = new Map<string, number | undefined>();
  /** What is being asked, one after the other. */
  #line: Promise<void> = Promise.resolve();

  constructor(session: Session) {
    this.#session = session;
    this.own = { is: "token", name: session.server.token };
    this.accounts = new ServerValue({ read: () => readingAccounts(session.link), send: change => changeAccounts(session.link, change), apply: applied });
  }

  #learn(news: Partial<Around>): void {
    this.around.set({ ...this.around.get(), ...news });
  }
  open = (sheet: AccountsSheet | undefined): void => this.#learn({ sheet });
  dismiss = (): void => this.#learn({ refusal: undefined });

  async load(): Promise<void> {
    await this.#line;
    await Promise.all([this.accounts.load(), this.#loadRest()]);
  }
  async #loadRest(): Promise<void> {
    const { link } = this.#session, before = this.around.get(), kept = <Value>(old: Reading<Value>, next: Reading<Value>) => (valueOf(next) === undefined && valueOf(old) !== undefined ? old : next);
    const [pools, realms, guarded] = await Promise.all([reading(() => readingPools(link)), reading(() => readingRealms(link)), reading(() => readingFactors(link))]);
    this.#learn({ pools: kept(before.pools, pools), realms: kept(before.realms, realms), guarded: kept(before.guarded, guarded) });
  }

  /** Why it cannot be done from here: somebody would be shut out. */
  obstacle(changes: AccountsChange[]): string | undefined {
    const accounts = this.accounts.value, lockout = accounts && lockoutBy(accounts, changes, this.own);
    return lockout && lockoutWords[lockout];
  }
  /** Shows at once, is sent one after the other, and is read again. @param sheet where it was typed */
  send(changes: AccountsChange[], sheet?: AccountsSheet): void {
    if (this.obstacle(changes)) return;
    void this.accounts.ask(changes).then(isDone => {
      const { refusal } = this.accounts.state.get();
      if (!isDone && refusal) {
        this.accounts.dismissRefusal();
        this.#learn({ refusal: { reason: refusal.reason, sheet: refusal.change === changes[0] ? sheet : undefined } });
      }
      return this.#loadRest();
    });
    this.dismiss();
  }
  /** For what shows once it has been read again. */
  ask(request: () => Promise<unknown>, sheet?: AccountsSheet): void {
    this.dismiss();
    this.#line = this.#line.then(async () => {
      const answer = await attempt(request);
      if ("refusal" in answer) this.#learn({ refusal: { reason: explain(answer.refusal), sheet } });
      await Promise.all([this.accounts.load(), this.#loadRest()]);
    });
  }

  /** Its secret is shown as soon as it is there, whatever becomes of its rights. */
  create(draft: TokenDraft): void {
    const { link } = this.#session;
    this.ask(async () => {
      const secret = await createToken(link, draft.user, draft.token), lost: Grant[] = [];
      this.open({ is: "secret", secret, lost });
      for (const grant of tokenGrants(draft)) if ("refusal" in (await attempt(() => changeAccounts(link, { is: "give", grant })))) lost.push(grant);
      if (lost.length) this.open({ is: "secret", secret, lost });
    }, { is: "token", draft });
  }
  /** Proxmox has no switch for a token: one that is off has come to its end. The end it had before is given back. */
  turn(token: Token, user: string, isOn: boolean): void {
    const { name } = tokenHolder(user, token), earlier = this.#earlierEnds.get(name);
    if (!isOn) this.#earlierEnds.set(name, token.end);
    this.send([{ is: "updateToken", user, token: { ...token, end: isOn ? (isOver(earlier) ? undefined : earlier) : Math.floor(now()) } }]);
  }
  renew(token: Token, user: string): void {
    const holder = tokenHolder(user, token), grants = this.accounts.value?.grants.filter(grant => isSameHolder(grant.holder, holder)) ?? [];
    this.ask(async () => this.open({ is: "secret", ...(await renewToken(this.#session.link, user, token, grants)) }));
  }
  /** Codes on paper are shown as soon as they are made. */
  add(draft: FactorDraft): void {
    const { link, server } = this.#session, { user } = draft;
    this.ask(async () => (draft.kind === "codes" ? addCodes(link, user, server.name, draft.seed, draft.name, draft.code) : this.open({ is: "recovery", codes: await makeRecoveryCodes(link, user), user })), { is: "factor", draft });
  }

  /** What a directory would change here, or has changed. */
  async report(realm: string, sync: RealmSync, isTrial: boolean): Promise<SyncReport> {
    const { link } = this.#session;
    let task = "";
    const failure = await this.#session.run(async () => (task = await syncRealm(link, realm, sync, isTrial)));
    if (failure) throw new Unread({ kind: "rejected", message: failure });
    return readSyncReport(await logOf(link, task));
  }
  synchronise(realm: RealmDefinition, sync: RealmSync): void {
    this.#learn({ work: `Synchronisation ${withDe(realm.id)}` });
    this.ask(() => this.report(realm.id, sync, false).finally(() => this.#learn({ work: undefined })), { is: "sync", realm });
  }
}
