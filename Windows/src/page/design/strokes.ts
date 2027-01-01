/** A stroke is bare, or has the colour of the gauge, or that of what is about to come, or is taken by somebody else. */
export type Part = "lit" | "added" | "taken" | "bare";
/** What a gauge shows: a share from 0 to 1, work nobody knows the end of, or something to say of each stroke. */
export type Reading = number | "working" | ((stroke: number, count: number) => Part);

const pitch = 5, thickness = 2.5;
/** How many strokes there are in a width, and where one of them starts. */
export const strokesIn = (width: number): number => Math.max(1, Math.floor((width + pitch - thickness) / pitch));
export const startOf = (stroke: number): number => stroke * pitch;

const isDark = window.matchMedia("(prefers-color-scheme: dark)");
const isCalm = window.matchMedia("(prefers-reduced-motion: reduce)");

/** Milliseconds for strokes to go by from one end to the other, and for a share to become the next one. */
const turn = 2400, change = 240;

/** A row of thin strokes, each on whole pixels of the screen: at 125 or 150 %, the usual scales of Windows, a stroke of two and a half would be blurred, and never the same way twice. */
export class Strokes {
  readonly #canvas: HTMLCanvasElement;
  readonly #watcher = new ResizeObserver(() => this.#fit());
  #reading: Reading = 0;
  /** The share that is about to be taken on top. */
  #added = 0;
  #frame = 0;

  constructor(canvas: HTMLCanvasElement) {
    this.#canvas = canvas;
    // Also when the window goes to a screen of another scale.
    this.#watcher.observe(canvas, { box: "device-pixel-content-box" });
    isDark.addEventListener("change", this.#draw);
  }

  close(): void {
    this.#watcher.disconnect();
    isDark.removeEventListener("change", this.#draw);
    cancelAnimationFrame(this.#frame);
  }

  show(reading: Reading, added = 0): void {
    this.#added = added;
    const before = this.#reading, start = performance.now();
    cancelAnimationFrame(this.#frame);
    if (typeof reading === "function") {
      this.#reading = reading;
      return this.#draw();
    }
    if (reading === "working") {
      this.#reading = reading;
      const pass = () => {
        this.#draw();
        this.#frame = requestAnimationFrame(pass);
      };
      return pass();
    }
    const from = typeof before === "number" && !isCalm.matches ? before : reading;
    const step = (now: number) => {
      const done = Math.min(1, Math.max(0, now - start) / change);
      this.#reading = from + (reading - from) * (1 - (1 - done) ** 3);
      this.#draw();
      if (done < 1 && from !== reading) this.#frame = requestAnimationFrame(step);
    };
    step(start);
  }

  /** As many pixels as the screen gives it: one of the canvas for one of the screen. */
  #fit(): void {
    const { left, right, top, bottom } = this.#canvas.getBoundingClientRect(), between = (from: number, to: number) => Math.round(to * window.devicePixelRatio) - Math.round(from * window.devicePixelRatio);
    [this.#canvas.width, this.#canvas.height] = [between(left, right), between(top, bottom)];
    this.#draw();
  }

  readonly #draw = (): void => {
    const { width: room, height } = this.#canvas, context = this.#canvas.getContext("2d");
    if (!context || !room || !height) return;
    const scale = window.devicePixelRatio, whole = (size: number) => Math.max(1, Math.round(size * scale)), step = whole(pitch), width = whole(thickness);
    const count = Math.max(1, Math.floor((room + step - width) / step)), part = this.#partOf(count), { color, caretColor, outlineColor, columnRuleColor } = getComputedStyle(this.#canvas);
    context.clearRect(0, 0, room, height);
    for (const [name, ink] of Object.entries({ lit: color, added: outlineColor, taken: columnRuleColor, bare: caretColor })) {
      context.beginPath();
      for (let index = 0; index < count; index += 1) if (part(index) === name) context.roundRect(index * step, 0, width, height, scale);
      context.fillStyle = ink;
      context.fill();
    }
  };

  #partOf(count: number): (index: number) => Part {
    const reading = this.#reading;
    if (typeof reading === "function") return index => reading(index, count);
    if (reading === "working") {
      const length = count * 0.22, head = ((performance.now() % turn) / turn) * (count + length);
      return index => (index >= head - length && index < head ? "lit" : "bare");
    }
    // Something is always more than nothing.
    const strokes = (share: number) => (share > 0 ? Math.max(1, Math.round(share * count)) : 0), lit = strokes(reading), added = lit + strokes(this.#added);
    return index => (index < lit ? "lit" : index < added ? "added" : "bare");
  }
}
