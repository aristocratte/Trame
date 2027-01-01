/** How a letter is made: a key by its place, and what is held meanwhile. */
export type Stroke = { code: string; shift: boolean; altGr: boolean };
export type Layout = ReadonlyMap<string, Stroke>;

/** Each key with what it writes: alone, with Shift, with AltGr. */
const layout = (keys: string): Layout => new Map(keys.trim().split(/\s+/).flatMap(entry => {
  const split = entry.indexOf(":"), code = entry.slice(0, split).replace(/^D(?=\d)/, "Digit").replace(/^K(?=[A-Z]$)/, "Key");
  return [...entry.slice(split + 1)].map((letter, rank): [string, Stroke] => [letter, { code, shift: rank === 1, altGr: rank === 2 }]);
}));
const letters = (keys: string, others = "") => [...keys.replace(/[^A-Z]/g, "")].map(letter => `K${letter}:${letter.toLowerCase()}${letter}`).join(" ") + " " + others;

const layouts = {
  american: layout(letters("QWERTYUIOPASDFGHJKLZXCVBNM", "Backquote:`~ D1:1! D2:2@ D3:3# D4:4$ D5:5% D6:6^ D7:7& D8:8* D9:9( D0:0) Minus:-_ Equal:=+ BracketLeft:[{ BracketRight:]} Backslash:\\| Semicolon:;: Quote:'\" Comma:,< Period:.> Slash:/?")),
  french: layout(letters("RTYUIOPSDFGHJKLXCVBN", "KQ:aA KW:zZ KE:eE€ KA:qQ KZ:wW Semicolon:mM Backquote:² D1:&1 D2:é2~ D3:\"3# D4:'4{ D5:(5[ D6:-6| D7:è7` D8:_8\\ D9:ç9^ D0:à0@ Minus:)°] Equal:=+} BracketRight:$£¤ Backslash:*µ Quote:ù% KM:,? Comma:;. Period::/ Slash:!§ IntlBackslash:<>")),
  german: layout(letters("WRTUIOPASDFGHJKLXCVBNM", "KQ:qQ@ KE:eE€ KY:zZ KZ:yY D1:1! D2:2\"² D3:3§³ D4:4$ D5:5% D6:6& D7:7/{ D8:8([ D9:9)] D0:0=} Minus:ß?\\ BracketLeft:üÜ BracketRight:+*~ Backslash:#' Semicolon:öÖ Quote:äÄ Comma:,; Period:.: Slash:-_ IntlBackslash:<>|")),
};
export const { american } = layouts;

type KeyboardAccess = { getLayoutMap(): Promise<ReadonlyMap<string, string>>; lock(): Promise<void> };
const keyboard = (navigator as Navigator & { keyboard?: KeyboardAccess }).keyboard;

/** That of this computer, as far as its letters tell. */
export async function layoutOfThisComputer(): Promise<Layout> {
  const map = await keyboard?.getLayoutMap().catch(() => undefined);
  return map?.get("KeyQ") === "a" ? layouts.french : map?.get("KeyY") === "z" ? layouts.german : american;
}
/** In full screen, even those Windows keeps for itself. Escape then has to be held to come back. */
export const takeEveryKey = (): void => void keyboard?.lock().catch(() => undefined);

const others: Record<string, { code: string; keysym: number }> = { "\n": { code: "Enter", keysym: 0xff0d }, "\t": { code: "Tab", keysym: 0xff09 }, " ": { code: "Space", keysym: 0x20 } };

/** What a letter is called over VNC, and the key that makes it. Without a stroke, the machine makes do with its name. */
export function keyFor(letter: string, layout: Layout): { keysym: number; stroke: Stroke | undefined } {
  const other = others[letter], point = letter.codePointAt(0)!;
  return other ? { keysym: other.keysym, stroke: { code: other.code, shift: false, altGr: false } } : { keysym: point < 0x100 ? point : 0x0100_0000 | point, stroke: layout.get(letter) };
}

/** A key by its name and its place. */
export type RemoteKey = { keysym: number; code: string };
export const shift: RemoteKey = { keysym: 0xffe1, code: "ShiftLeft" }, altGr: RemoteKey = { keysym: 0xfe03, code: "AltRight" };
const control: RemoteKey = { keysym: 0xffe3, code: "ControlLeft" }, alt: RemoteKey = { keysym: 0xffe9, code: "AltLeft" };

export type Combination = { title: string; keys: RemoteKey[] };
/** Opens the session of Windows, restarts an old Linux. */
export const controlAltDelete: Combination = { title: "Ctrl Alt Suppr", keys: [control, alt, { keysym: 0xffff, code: "Delete" }] };
/** What this computer keeps for itself, by family. */
export const combinations: Combination[][] = [
  [controlAltDelete],
  [{ title: "Échap", keys: [{ keysym: 0xff1b, code: "Escape" }] }, { title: "Alt Tab", keys: [alt, { keysym: 0xff09, code: "Tab" }] }, { title: "Windows", keys: [{ keysym: 0xffeb, code: "MetaLeft" }] }],
  // From one text console of Linux to the next.
  [1, 2, 3, 4, 5, 6].map(rank => ({ title: `Ctrl Alt F${rank}`, keys: [control, alt, { keysym: 0xffbd + rank, code: `F${rank}` }] })),
];
