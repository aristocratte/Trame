import { FitAddon } from "@xterm/addon-fit";
import { SearchAddon } from "@xterm/addon-search";
import { WebLinksAddon } from "@xterm/addon-web-links";
import { WebglAddon } from "@xterm/addon-webgl";
import { type ITheme, Terminal } from "@xterm/xterm";
import "@xterm/xterm/css/xterm.css";
import { remembered, Store } from "../store.ts";
import { SilenceWatch } from "./silence.ts";

/** Dark in both themes, in the hues of the app. Orange is dark enough under a selection for every colour to be read on it. */
const theme: ITheme = {
  background: "#1a1a1c", foreground: "#e4e4e7", cursor: "#f2682a", cursorAccent: "#1a1a1c", selectionBackground: "#5a2f1b", selectionInactiveBackground: "#3b2a22", scrollbarSliderBackground: "#ffffff22", scrollbarSliderHoverBackground: "#ffffff33", scrollbarSliderActiveBackground: "#ffffff44",
  black: "#3f3f46", red: "#ee6a5f", green: "#46b97c", yellow: "#e5b344", blue: "#5c9bff", magenta: "#e0689f", cyan: "#35b5c4", white: "#c6c6cc",
  brightBlack: "#8c8c94", brightRed: "#ff9489", brightGreen: "#75dba4", brightYellow: "#f8d276", brightBlue: "#94beff", brightMagenta: "#f79dc4", brightCyan: "#7adbe6", brightWhite: "#fafafa",
};
const found = { matchBackground: "#4a3a1e", activeMatchBackground: "#8a5a1c", matchOverviewRuler: "#e5b344", activeMatchColorOverviewRuler: "#f2682a" };

export const sizes = { least: 9, usual: 13, most: 24 };
/** How big somebody likes it, from one launch to the next. */
export const typeSize = remembered<string>("console.typeSize", String(sizes.usual));
export const resizeType = (step: number): void => typeSize.set(String(Math.min(sizes.most, Math.max(sizes.least, step ? Number(typeSize.get()) + step : sizes.usual))));

/** A terminal that stays as it is when it is not on show. @property title what the program in it calls itself, `aris@home-lab: ~` @property search nothing when nobody is looking for anything */
export class TerminalFace {
  readonly is = "terminal";
  /** Goes wherever it is shown. */
  readonly element = document.createElement("div");
  readonly state = new Store<{ title: string; hasSelection: boolean; search: string | undefined }>({ title: "", hasSelection: false, search: undefined });
  readonly silence = new SilenceWatch();
  /** Who hears what is typed, once there is somebody. */
  onType: (bytes: Uint8Array) => void = () => {};
  onResize: (columns: number, rows: number) => void = () => {};
  readonly #terminal = new Terminal({ allowProposedApi: true, theme, fontFamily: "\"Cascadia Mono\", Menlo, Consolas, monospace", fontSize: Number(typeSize.get()), lineHeight: 1.15, cursorBlink: true, scrollback: 10_000, macOptionIsMeta: true });
  readonly #fit = new FitAddon();
  readonly #finder = new SearchAddon();
  #isOpen = false;
  #stop = typeSize.watch(() => {
    this.#terminal.options.fontSize = Number(typeSize.get());
    this.fit();
  });

  constructor() {
    const terminal = this.#terminal, type = (bytes: Uint8Array) => (this.silence.type(), this.onType(bytes));
    this.element.dataset.console = "terminal";
    terminal.loadAddon(this.#fit);
    terminal.loadAddon(this.#finder);
    // What a machine writes may lead to a page, for whoever asks for it.
    terminal.loadAddon(new WebLinksAddon((event, address) => (event.ctrlKey || event.metaKey) && void window.trame.openLink(address)));
    terminal.onData(text => type(new TextEncoder().encode(text)));
    terminal.onBinary(text => type(Uint8Array.from(text, letter => letter.charCodeAt(0))));
    terminal.onResize(({ cols, rows }) => this.onResize(cols, rows));
    terminal.onTitleChange(title => this.#learn({ title }));
    terminal.onSelectionChange(() => this.#learn({ hasSelection: terminal.hasSelection() }));
    terminal.attachCustomKeyEventHandler(event => this.#isForMachine(event));
  }

  #learn(news: Partial<ReturnType<typeof this.state.get>>): void {
    this.state.set({ ...this.state.get(), ...news });
  }

  get size(): [columns: number, rows: number] {
    return [this.#terminal.cols, this.#terminal.rows];
  }

  /** Everything goes to the machine, except what every terminal of Windows keeps: Ctrl C copies what is selected, Ctrl V pastes. */
  #isForMachine(event: KeyboardEvent): boolean {
    if (event.type !== "keydown" || !event.ctrlKey || event.altKey || event.metaKey) return true;
    const key = event.key.toLowerCase(), act = (perform: () => void) => (event.preventDefault(), perform(), false);
    if (key === "c" && (event.shiftKey || this.#terminal.hasSelection())) return act(() => this.copy());
    // The page then gives us what is in the clipboard.
    if (key === "v" && window.trame.system !== "darwin") return false;
    if (key === "f" && event.shiftKey) return act(() => this.#learn({ search: "" }));
    if (key === "+" || key === "-" || (key === "0" && !event.shiftKey)) return act(() => resizeType(key === "0" ? 0 : Number(`${key}1`)));
    // From one section of the machine to the next.
    return !/^[1-9]$/.test(key) || event.shiftKey;
  }

  /** It is on show in there, from now on. */
  show(place: HTMLElement): () => void {
    place.append(this.element);
    if (!this.#isOpen) {
      this.#isOpen = true;
      this.#terminal.open(this.element);
      try {
        const painter = new WebglAddon();
        // It then goes on without, a little slower.
        painter.onContextLoss(() => painter.dispose());
        this.#terminal.loadAddon(painter);
      } catch {
        // No graphics card to draw it with.
      }
    }
    const watcher = new ResizeObserver(() => this.fit());
    watcher.observe(place);
    return () => {
      watcher.disconnect();
      this.element.remove();
    };
  }

  fit(): void {
    if (this.element.clientHeight > 0) this.#fit.fit();
  }

  hear(bytes: Uint8Array): Promise<void> {
    this.silence.hear(bytes);
    return new Promise(resolve => this.#terminal.write(bytes, resolve));
  }

  /** As if it had been typed. */
  press(text: string): void {
    this.#terminal.input(text);
  }

  focus = (): void => this.#terminal.focus();
  copy = (): void => void navigator.clipboard.writeText(this.#terminal.getSelection());
  paste = async (): Promise<void> => this.#terminal.paste(await navigator.clipboard.readText());
  /** Empties it, without changing anything in the machine. */
  clear = (): void => this.#terminal.clear();

  /** Looks for something, upwards first: what matters came last. Nothing to stop. */
  find(search: string | undefined, direction: "up" | "down" = "up"): void {
    this.#learn({ search });
    if (!search) return this.#finder.clearDecorations();
    if (direction === "up") this.#finder.findPrevious(search, { decorations: found });
    else this.#finder.findNext(search, { decorations: found });
  }

  end(): void {
    this.silence.end();
    this.#terminal.options.cursorBlink = false;
  }

  dispose(): void {
    this.#stop();
    this.end();
    this.#terminal.dispose();
    this.element.remove();
  }
}
