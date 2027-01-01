import { type Reading, reading, valueOf } from "../machines/file.ts";
import { Store } from "../store.ts";
import { attempt } from "./link.ts";
import { explain } from "./refusal.ts";

export type ServerState<Value, Change> = { reading: Reading<Value>; /** Asked for and not answered yet. @property base what was on screen when it was made */ queue: { change: Change; base: Value }[]; refusal: { reason: string; change: Change } | undefined };

type Ways<Value, Change> = {
  read: () => Promise<Value>;
  /** Is given what was on screen when the change was asked for, then what the server has said last. They differ when somebody else has changed something in between. */
  send: (change: Change, base: Value, latest: Value) => Promise<unknown>;
  apply: (value: Value, change: Change) => Value;
};

/** Something the server keeps and changes at once, without anything to apply: reads it, sends what is asked, and reads it again. A change shows before the server has answered, and goes away if it refuses. */
export class ServerValue<Value, Change> {
  readonly state = new Store<ServerState<Value, Change>>({ reading: undefined, queue: [], refusal: undefined });
  readonly #ways: Ways<Value, Change>;
  #isSending = false;
  /** Tells an answer that was on its way when something changed. */
  #changes = 0;

  constructor(ways: Ways<Value, Change>) {
    this.#ways = ways;
  }

  #learn(news: Partial<ServerState<Value, Change>>): void {
    this.state.set({ ...this.state.get(), ...news });
  }

  /** What it will be once the server has answered. */
  get value(): Value | undefined {
    return this.in(this.state.get());
  }
  readonly in = ({ reading, queue }: ServerState<Value, Change>): Value | undefined => {
    const told = valueOf(reading);
    return told === undefined ? undefined : queue.reduce<Value>((value, { change }) => this.#ways.apply(value, change), told);
  };

  async load(): Promise<void> {
    const before = this.#changes, answer = await reading(this.#ways.read);
    // What was read stays on show while the server does not answer.
    if (before === this.#changes && (answer && "value" in answer || valueOf(this.state.get().reading) === undefined)) this.#learn({ reading: answer });
  }

  /** Sent one by one, since each counts on those before it. @returns whether all of them went through */
  async ask(changes: Change[]): Promise<boolean> {
    let base = this.value;
    if (base === undefined) return false;
    const requests = changes.map(change => {
      const request = { change, base: base! };
      base = this.#ways.apply(base!, change);
      return request;
    });
    this.#learn({ refusal: undefined, queue: [...this.state.get().queue, ...requests] });
    if (!this.#isSending) await this.#sendQueue();
    return !this.state.get().refusal;
  }
  dismissRefusal(): void {
    this.#learn({ refusal: undefined });
  }

  async #sendQueue(): Promise<void> {
    this.#isSending = true;
    for (let [request] = this.state.get().queue; request; [request] = this.state.get().queue) {
      const { change, base } = request, latest = valueOf(this.state.get().reading)!;
      this.#changes += 1;
      const answer = await attempt(async () => {
        await this.#ways.send(change, base, latest);
        return this.#ways.read();
      });
      // Both at once, or the change would count twice.
      if ("value" in answer) this.#learn({ reading: answer, queue: this.state.get().queue.slice(1) });
      else {
        // The ones after it counted on it.
        this.#learn({ refusal: { reason: explain(answer.refusal), change }, queue: [] });
        await this.load();
      }
    }
    this.#isSending = false;
  }
}
