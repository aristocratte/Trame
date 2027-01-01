declare module "@novnc/novnc" {
  /** What we use of it: see docs/API.md there. */
  export default class RFB extends EventTarget {
    /** @param channel anything that looks like a data channel */
    constructor(target: HTMLElement, channel: object, options: { credentials: { password: string } });
    scaleViewport: boolean;
    focusOnClick: boolean;
    background: string;
    /** Draws a dot where the machine shows no pointer of its own. */
    showDotCursor: boolean;
    /** @param code the key by its place, `KeyA`: the machine hears that when it can, and the letter otherwise @param isDown nothing to press and let go */
    sendKey(keysym: number, code: string | null, isDown?: boolean): void;
    focus(): void;
    disconnect(): void;
  }
}
