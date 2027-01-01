import RFB from "@novnc/novnc";
import type { ConsoleLine } from "../../bridge.ts";
import { remembered, Store } from "../store.ts";
import { altGr, american, keyFor, type Layout, layoutOfThisComputer, type RemoteKey, shift } from "./keyboard.ts";

/** As large as there is room for, or as large as it is. */
export const screenFit = remembered<"fitted" | "real">("console.fit", "fitted");
/** Each machine has its own keyboard, and never says which: most systems have an American one until they are installed. */
export const screenKeyboard = (server: string, machine: number): Store<"same" | "american"> => remembered<"same" | "american">(`console.keyboard.${server}.${machine}`, "same");

/** What noVNC takes for a line: it puts what it wants to hear in there itself. */
type Channel = { binaryType: string; protocol: string; readyState: string; onopen: unknown; onerror: unknown; onmessage: ((event: { data: ArrayBuffer }) => void) | null; onclose: ((event: object) => void) | null; send: (bytes: Uint8Array) => void; close: () => void };

/** The screen of a virtual machine, its keyboard and its pointer: a VNC conversation. */
export class ScreenFace {
  readonly is = "screen";
  readonly element = document.createElement("div");
  /** @property isTyping a text is being typed, letter by letter */
  readonly state = new Store({ hasShown: false, isTyping: false });
  keyboard: "same" | "american" = "same";
  #screen: RFB | undefined;
  #text: string[] = [];
  /** What is held down that the machine knows under another name. */
  readonly #held = new Map<string, RemoteKey>();
  /** Opens while somebody is looking: until then, nothing more is taken from the machine. */
  #seen = Promise.withResolvers<void>();
  #heard: Promise<void> = Promise.resolve();
  #channel: Channel | undefined;

  constructor() {
    this.element.dataset.console = "screen";
    this.element.addEventListener("keydown", event => this.#translate(event), { capture: true });
    this.element.addEventListener("keyup", event => this.#translate(event), { capture: true });
  }

  /** @param live it shows something @param over with the reason, when there is one */
  begin(line: ConsoleLine, live: () => void, over: (reason: string | undefined) => void): void {
    const channel: Channel = { binaryType: "arraybuffer", protocol: "", readyState: "open", onopen: null, onerror: null, onmessage: null, onclose: null, send: bytes => line.send(bytes), close: () => line.close() };
    this.#channel = channel;
    const screen = (this.#screen = new RFB(this.element, channel, { credentials: { password: line.password } }));
    let fault: string | undefined;
    screen.background = "transparent";
    screen.showDotCursor = true;
    screen.addEventListener("connect", () => {
      this.state.set({ ...this.state.get(), hasShown: true });
      live();
    });
    screen.addEventListener("securityfailure", event => (fault = `Le serveur VNC a refusé\u00A0: ${(event as CustomEvent<{ reason?: string }>).detail.reason ?? "mot de passe expiré"}`));
    screen.addEventListener("disconnect", event => over(fault ?? ((event as CustomEvent<{ clean: boolean }>).detail.clean ? undefined : "L’écran a cessé de répondre.")));
    this.#fit();
  }

  hear(bytes: Uint8Array): Promise<void> {
    return (this.#heard = this.#heard.then(async () => {
      await this.#seen.promise;
      // A copy: the bytes come out of a longer buffer.
      this.#channel?.onmessage?.({ data: Uint8Array.from(bytes).buffer });
    }));
  }

  /** The line has come to its end. What it said last is read first. */
  hangUp(): void {
    this.#seen.resolve();
    void this.#heard.then(() => this.#channel?.onclose?.({ code: 1000, reason: "" }));
  }

  show(place: HTMLElement): () => void {
    place.append(this.element);
    this.#seen.resolve();
    const stop = screenFit.watch(() => this.#fit());
    this.#fit();
    return () => {
      stop();
      this.element.remove();
      this.#seen = Promise.withResolvers();
    };
  }

  #fit(): void {
    if (this.#screen) this.#screen.scaleViewport = screenFit.get() === "fitted";
  }

  focus = (): void => this.#screen?.focus();

  /** Presses keys together, then lets go of them. */
  press(keys: RemoteKey[]): void {
    for (const { keysym, code } of keys) this.#screen?.sendKey(keysym, code, true);
    for (const { keysym, code } of keys.toReversed()) this.#screen?.sendKey(keysym, code, false);
  }

  /** With an American keyboard on the other side, the same key does not write the same letter: the one that does is pressed instead. */
  #translate(event: KeyboardEvent): void {
    const screen = this.#screen, known = this.#held.get(event.code), send = (key: RemoteKey, isDown: boolean) => screen?.sendKey(key.keysym, key.code, isDown);
    if (event.type === "keyup" && known) {
      this.#held.delete(event.code);
      send(known, false);
    } else if (this.keyboard === "american" && event.type === "keydown" && [...event.key].length === 1) {
      const { keysym, stroke } = keyFor(event.key, american), key = { keysym, code: stroke?.code ?? "" }, isOrder = event.ctrlKey && !event.getModifierState("AltGraph");
      const wrong = isOrder || !stroke ? [] : [...(stroke.shift === event.shiftKey ? [] : [{ key: shift, isDown: event.shiftKey }]), ...(event.getModifierState("AltGraph") ? [{ key: altGr, isDown: true }] : [])];
      for (const { key, isDown } of wrong) send(key, !isDown);
      send(key, true);
      for (const { key, isDown } of wrong) send(key, isDown);
      this.#held.set(event.code, key);
    } else return;
    event.preventDefault();
    event.stopImmediatePropagation();
  }

  /** Types a text as if it came from the keyboard: how to paste into a login screen. Thirty letters go in a second, or the machine would miss some. */
  async type(text: string): Promise<void> {
    this.#text.push(...text.replaceAll("\r\n", "\n").slice(0, 10_000));
    if (this.state.get().isTyping) return;
    this.state.set({ ...this.state.get(), isTyping: true });
    const layout: Layout = this.keyboard === "american" ? american : await layoutOfThisComputer();
    for (let letter = this.#text.shift(); letter !== undefined; letter = this.#text.shift()) {
      const { keysym, stroke } = keyFor(letter, layout);
      this.press([...(stroke?.shift ? [shift] : []), ...(stroke?.altGr ? [altGr] : []), { keysym, code: stroke?.code ?? "" }]);
      await new Promise(resolve => setTimeout(resolve, 34));
    }
    this.state.set({ ...this.state.get(), isTyping: false });
  }
  stopTyping = (): void => void (this.#text = []);
  paste = async (): Promise<void> => this.type(await navigator.clipboard.readText());

  end(): void {
    this.stopTyping();
  }

  dispose(): void {
    this.end();
    this.#screen?.disconnect();
    this.element.remove();
  }
}
