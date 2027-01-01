import { Store } from "../store.ts";

/** Whether something is written where the cursor of a terminal waits: a prompt, a question. Knows just enough of what a terminal understands to tell letters from orders. */
export class CursorLine {
  isEmpty = true;
  /** `begun`: after `ESC`. `control`: `ESC [ … letter`. `text`: `ESC ] … BEL`, a title for example. `ending`: after an `ESC` inside a text, `ESC \` ends it. */
  #order: "none" | "begun" | "control" | "text" | "ending" = "none";

  read(bytes: Uint8Array): void {
    for (const byte of bytes) this.#read(byte);
  }

  #read(byte: number): void {
    const letter = String.fromCharCode(byte);
    if (byte === 0x18 || byte === 0x1a) this.#order = "none";
    else if (this.#order === "text") this.#order = byte === 0x07 ? "none" : byte === 0x1b ? "ending" : "text";
    else if (this.#order === "ending") this.#order = letter === "\\" ? "none" : "text";
    else if (byte === 0x1b) this.#order = "begun";
    // Between the two: `ESC ( B` chooses letters.
    else if (this.#order === "begun") this.#order = letter === "[" ? "control" : "]P_^".includes(letter) ? "text" : byte >= 0x20 && byte <= 0x2f ? "begun" : "none";
    else if (this.#order === "control") {
      if (byte < 0x40 || byte > 0x7e) return;
      this.#order = "none";
      // The cursor goes somewhere else, or what was there is erased.
      if ("HfJKABEFdG".includes(letter)) this.isEmpty = true;
    } else if (byte === 0x0a || byte === 0x0d) this.isEmpty = true;
    else if (byte > 0x20) this.isEmpty = false;
  }
}

/** `waitingForReturn`: somebody may well be there. `deaf`: somebody has typed, and nothing came back. */
export type Silence = "none" | "waitingForReturn" | "deaf";

/**
 * Tells when a terminal that is open looks dead.
 *
 * What was written before the line opened is not written again: a login only shows once somebody presses Return. And without a login on its serial port, a machine does not even answer that.
 */
export class SilenceWatch {
  readonly depth = new Store<Silence>("none");
  readonly #patience: number;
  readonly #line = new CursorLine();
  #hasTyped = false;
  #hasAnswered = false;
  #timer: ReturnType<typeof setTimeout> | undefined;

  /** @param patience how long nothing has to happen, in milliseconds */
  constructor(patience = 1_500) {
    this.#patience = patience;
  }

  /** The line has just opened. */
  begin(): void {
    this.#wait();
  }

  hear(bytes: Uint8Array): void {
    // From the first answer on, there is somebody.
    if (!bytes.length || this.#hasAnswered) return;
    if (this.#hasTyped) this.#hasAnswered = true;
    else this.#line.read(bytes);
    this.#wait();
  }

  type(): void {
    if (this.#hasAnswered) return;
    this.#hasTyped = true;
    this.#wait();
  }

  end(): void {
    clearTimeout(this.#timer);
  }

  #wait(): void {
    this.depth.set("none");
    clearTimeout(this.#timer);
    if (this.#hasAnswered) return;
    // A machine under load takes its time to answer.
    this.#timer = setTimeout(() => this.depth.set(!this.#line.isEmpty ? "none" : this.#hasTyped ? "deaf" : "waitingForReturn"), this.#hasTyped ? this.#patience * 3 : this.#patience);
  }
}
