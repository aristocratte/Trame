import type { ConsoleTarget, Refusal } from "../../bridge.ts";
import type { Link } from "../servers/link.ts";
import { explain } from "../servers/refusal.ts";
import { Store } from "../store.ts";
import { ScreenFace } from "./screen.ts";
import { TerminalFace } from "./terminal.ts";

/** `screen`: its picture, its keyboard and its pointer. `terminal`: text, the serial port of a virtual machine or the login of a container. */
export type ConsoleKind = "screen" | "terminal";

/** `hungUp`: somebody has left the session, or the machine has turned itself off. `broken`: the line broke. `refused`: it never opened. `forbidden`: for want of a right, in Proxmox's own words. */
export type Ending = { is: "hungUp" } | { is: "broken" | "refused" | "forbidden"; reason: string };
export type Stage = "connecting" | "live" | Ending;

/** One conversation with a machine, from the moment it is asked for to its end. The next one starts from nothing. What the machine shows stays after the end, to be read. */
export class ConsoleCall {
  readonly face: TerminalFace | ScreenFace;
  readonly stage = new Store<Stage>("connecting");
  #close: () => void = () => {};
  #isOver = false;

  constructor(link: Link, target: ConsoleTarget) {
    this.face = target.is === "screen" ? new ScreenFace() : new TerminalFace();
    void this.#open(link, target);
  }

  get kind(): ConsoleKind {
    return this.face.is;
  }

  /** Whether there has been something to see. */
  get hasShown(): boolean {
    return this.face.is === "screen" ? this.face.state.get().hasShown : this.stage.get() !== "connecting" && !this.#wasRefused;
  }
  #wasRefused = false;

  async #open(link: Link, target: ConsoleTarget): Promise<void> {
    const { face } = this, answer = await link.openConsole(target, {
      hear: bytes => face.hear(bytes),
      end: refusal => (face.is === "screen" && !refusal ? face.hangUp() : this.#end(refusal)),
    });
    if (!answer.ok) return this.#end(answer.refusal);
    const { line } = answer;
    // Somebody has had enough before it was there.
    if (this.#isOver) return line.close();
    this.#close = () => line.close();
    if (face.is === "screen") return face.begin(line, () => this.stage.set("live"), reason => (reason ? this.#end({ kind: "rejected", message: reason }) : this.#end(undefined)));
    face.onType = bytes => line.send(bytes);
    face.onResize = (columns, rows) => line.resize(columns, rows);
    line.resize(...face.size);
    face.silence.begin();
    this.stage.set("live");
  }

  #end(refusal: Refusal | undefined): void {
    if (this.#isOver) return;
    this.#isOver = true;
    this.#wasRefused = this.stage.get() === "connecting";
    this.#close();
    this.face.end();
    const reason = !refusal ? "" : refusal.kind === "unreachable" || refusal.kind === "forbidden" ? refusal.message : explain(refusal);
    this.stage.set(!refusal ? { is: "hungUp" } : { is: !this.#wasRefused ? "broken" : refusal.kind === "forbidden" ? "forbidden" : "refused", reason });
  }

  hangUp(): void {
    this.#isOver = true;
    this.#close();
    this.face.dispose();
  }
}
