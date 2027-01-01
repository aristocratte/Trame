import type { Account } from "../../proxmox/accounts.ts";
import { readingAccounts } from "../../proxmox/accounts.ts";
import { type BackupJob, readingJobs } from "../../proxmox/backupJobs.ts";
import { type MetricServer, readingMetrics } from "../../proxmox/metrics.ts";
import { addRule, addTarget, changeRule, changeTarget, type Plan, readingPlan, removeRule, removeTarget, type Target, testTarget } from "../../proxmox/notifications.ts";
import { type Reading, reading, valueOf } from "../../machines/file.ts";
import { attempt, type Link } from "../../servers/link.ts";
import { explain } from "../../servers/refusal.ts";
import { Store } from "../../store.ts";
import { withDe } from "../../words/french.ts";
import { titleOf } from "./channels.ts";
import { draftOfTarget, firstRule, type MetricDraft, type RuleDraft, secretsOf, type TargetDraft, targetOf } from "./drafts.ts";

/** What can be open over the page. Each holds what was typed in it, to be opened again when Proxmox refuses it. */
export type NotificationsSheet = { is: "target"; draft: TargetDraft } | { is: "rule"; draft: RuleDraft } | { is: "metrics"; draft: MetricDraft };
/** @property accounts those that can be written to by their name @property strays the scheduled backups that tell what became of them without asking the rules */
export type Content = { plan: Plan; accounts: Account[]; strays: BackupJob[] };
/** What became of the last trial of a target. `left`: when, in seconds. */
export type Trial = { is: "running" | "failed" } | { is: "left"; at: number };
type State = {
  content: Reading<Content>;
  metrics: Reading<MetricServer[]>;
  trials: Record<string, Trial>;
  sheet: NotificationsSheet | undefined;
  /** @property sheet where it can be corrected, when there is something to correct */
  refusal: { reason: string; sheet?: NotificationsSheet | undefined } | undefined;
};
/** Its result goes by a mail of its own, or nowhere, whatever the rules say. */
const goesAstray = ({ notice, recipients }: BackupJob) => (notice === "auto" ? !!recipients : notice !== "notification-system");

/** What the server tells, to whom, and whether it gets there. */
export class NotificationsDesk {
  readonly state = new Store<State>({ content: undefined, metrics: undefined, trials: {}, sheet: undefined, refusal: undefined });
  readonly link: Link;

  constructor(link: Link) {
    this.link = link;
  }

  #learn(news: Partial<State>): void {
    this.state.set({ ...this.state.get(), ...news });
  }
  open = (sheet: NotificationsSheet | undefined): void => this.#learn({ sheet });
  dismiss = (): void => this.#learn({ refusal: undefined });
  #refuse = (reason: string, sheet?: NotificationsSheet): void => this.#learn({ refusal: { reason, sheet } });
  #try = (id: string, trial: Trial | undefined): void => { const { [id]: _, ...others } = this.state.get().trials; this.#learn({ trials: trial ? { ...others, [id]: trial } : others }); };

  load = async (): Promise<void> => {
    const { link } = this, kept = <Value>(old: Reading<Value>, next: Reading<Value>) => (valueOf(next) === undefined && valueOf(old) !== undefined ? old : next);
    const [content, metrics] = await Promise.all([
      reading(async (): Promise<Content> => {
        const [plan, accounts, jobs] = await Promise.all([readingPlan(link), attempt(() => readingAccounts(link)), attempt(() => readingJobs(link))]);
        return { plan, accounts: "value" in accounts ? accounts.value.users : [], strays: "value" in jobs ? jobs.value.filter(goesAstray) : [] };
      }), reading(() => readingMetrics(link)),
    ]);
    const before = this.state.get();
    this.#learn({ content: kept(before.content, content), metrics: kept(before.metrics, metrics) });
  };
  /** Does one thing, then reads again. @param sheet where it was typed */
  async ask(request: () => Promise<unknown>, sheet?: NotificationsSheet): Promise<void> {
    this.dismiss();
    const answer = await attempt(request);
    if ("refusal" in answer) this.#refuse(explain(answer.refusal), sheet);
    await this.load();
  }

  /** A new one comes with the rule that leads there, and is tried at once. */
  async save(draft: TargetDraft, plan: Plan): Promise<void> {
    const { link } = this, { origin } = draft, target = targetOf(draft, plan), rule = origin ? undefined : firstRule(draft, target, plan);
    this.dismiss();
    const saved = await attempt(() => (origin ? changeTarget(link, origin, target, secretsOf(draft)) : addTarget(link, target, secretsOf(draft))));
    if ("refusal" in saved) return this.#refuse(explain(saved.refusal), { is: "target", draft });
    // From here on it is there: nothing of it has to be typed again.
    const led = rule && (await attempt(() => addRule(link, rule)));
    await this.load();
    if (led && "refusal" in led) return this.#refuse(explain(led.refusal));
    // What had not left may leave now. What had was sent otherwise.
    if (!origin || this.state.get().trials[target.id]?.is === "failed") await this.test(target);
    else this.#try(target.id, undefined);
  }
  async test(target: Target): Promise<void> {
    if (this.state.get().trials[target.id]?.is === "running") return;
    this.dismiss();
    this.#try(target.id, { is: "running" });
    const answer = await attempt(() => testTarget(this.link, target.id));
    this.#try(target.id, "value" in answer ? { is: "left", at: Date.now() / 1000 } : { is: "failed" });
    if ("refusal" in answer) this.#refuse(`L’essai ${withDe(titleOf(target))} n’est pas parti\u00A0: ${explain(answer.refusal)}`, { is: "target", draft: draftOfTarget(target) });
  }
  /** Proxmox keeps a target that a rule leads to: the rules let go of it first, and one that led nowhere else goes with it. */
  remove = (target: Target, { rules }: Plan): Promise<void> => this.ask(async () => {
    for (const rule of target.origin === "user-created" ? rules.filter(({ targets }) => targets.includes(target.id)) : []) {
      const targets = rule.targets.filter(id => id !== target.id);
      await (!targets.length && rule.origin === "user-created" ? removeRule(this.link, rule.id) : changeRule(this.link, rule, { ...rule, targets }));
    }
    await removeTarget(this.link, target);
  });
}
