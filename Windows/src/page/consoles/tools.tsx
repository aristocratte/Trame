import { AArrowDown, AArrowUp, Check, ChevronDown, ChevronUp, ClipboardPaste, Copy, CornerDownLeft, Eraser, Keyboard, type LucideIcon, Maximize, Scan, Search, Square, X } from "lucide-react";
import { type ButtonHTMLAttributes, type CSSProperties, useEffect, useId, useRef } from "react";
import { IconButton } from "../design/controls.tsx";
import { NativeMenu } from "../design/overlays.tsx";
import { type Store, useStore } from "../store.ts";
import styles from "./consoles.module.css";
import { combinations, controlAltDelete } from "./keyboard.ts";
import { type ScreenFace, screenFit } from "./screen.ts";
import { resizeType, sizes, type TerminalFace, typeSize } from "./terminal.ts";

/** One thing to do with a console: in words, or as a symbol alone where there is no room for them. */
export const Tool = ({ icon: Icon, title, isNamed = true, help = title, ...rest }: { icon: LucideIcon; title: string; isNamed?: boolean; help?: string } & ButtonHTMLAttributes<HTMLButtonElement>) => (
  // What is pressed here leaves the keyboard to the machine.
  <button type="button" className={styles.tool} aria-label={title} title={help} onMouseDown={event => event.preventDefault()} {...rest}>
    <Icon size={15} strokeWidth={1.9} aria-hidden />
    {isNamed && <span>{title}</span>}
  </button>
);

export function TerminalTools({ face }: { face: TerminalFace }) {
  const { hasSelection, search } = useStore(face.state), size = Number(useStore(typeSize));
  return (
    <>
      <Tool icon={Copy} title="Copier" help="Copier (Ctrl Maj C)" disabled={!hasSelection} onClick={face.copy} />
      <Tool icon={ClipboardPaste} title="Coller" help="Coller (Ctrl V)" onClick={() => void face.paste()} />
      <Tool icon={Search} title="Chercher" help="Chercher (Ctrl Maj F)" onClick={() => face.find(search === undefined ? "" : undefined)} />
      <Tool icon={Eraser} title="Effacer" help="Vide le terminal, sans rien changer dans la machine" onClick={face.clear} />
      <Tool icon={AArrowDown} title="Texte plus petit" help="Texte plus petit (Ctrl −)" isNamed={false} disabled={size <= sizes.least} onClick={() => resizeType(-1)} />
      <Tool icon={AArrowUp} title="Texte plus grand" help="Texte plus grand (Ctrl +)" isNamed={false} disabled={size >= sizes.most} onClick={() => resizeType(1)} />
    </>
  );
}

/** @param keyboard which one the machine believes it has */
export function ScreenTools({ face, keyboard }: { face: ScreenFace; keyboard: Store<"same" | "american"> }) {
  const { isTyping } = useStore(face.state), fit = useStore(screenFit), chosen = useStore(keyboard), menu = useId(), anchor = `--${useId().replace(/[^a-z0-9]/gi, "")}`;
  useEffect(() => void (face.keyboard = chosen), [face, chosen]);
  const layout = (title: string, value: "same" | "american") => ({ title, ...(chosen === value ? { icon: Check } : {}), choose: () => keyboard.set(value) });
  return (
    <>
      <Tool icon={CornerDownLeft} title={controlAltDelete.title} onClick={() => face.press(controlAltDelete.keys)} />
      <Tool icon={Keyboard} title="Clavier" help="Touches que cet ordinateur garde pour lui" popoverTarget={menu} style={{ anchorName: anchor } as CSSProperties} />
      <NativeMenu id={menu} anchor={anchor} families={[...combinations.slice(1).map(family => family.map(({ title, keys }) => ({ title, choose: () => face.press(keys) }))), [layout("Clavier comme celui-ci", "same"), layout("Clavier américain (QWERTY)", "american")]]} />
      {/* Letter by letter: a long text takes its time. */}
      {isTyping ? <Tool icon={Square} title="Arrêter" onClick={face.stopTyping} /> : <Tool icon={ClipboardPaste} title="Coller" onClick={() => void face.paste()} />}
      <Tool icon={fit === "fitted" ? Scan : Maximize} title={fit === "fitted" ? "Taille réelle" : "Ajuster"} onClick={() => screenFit.set(fit === "fitted" ? "real" : "fitted")} />
    </>
  );
}

/** Looks for something in a terminal, over a corner of it. */
export function TerminalFinder({ face }: { face: TerminalFace }) {
  const { search } = useStore(face.state), field = useRef<HTMLInputElement>(null), isOpen = search !== undefined;
  useEffect(() => {
    if (isOpen) return field.current?.focus();
  }, [isOpen]);
  if (!isOpen) return null;
  const close = () => {
    face.find(undefined);
    face.focus();
  };
  return (
    <div className={styles.finder}>
      <Search size={14} strokeWidth={2} aria-hidden />
      <input
        ref={field} aria-label="Chercher dans le terminal" placeholder="Chercher" value={search} onChange={event => face.find(event.target.value)}
        onKeyDown={event => {
          if (event.key === "Enter") face.find(search, event.shiftKey ? "down" : "up");
          if (event.key === "Escape") close();
          event.stopPropagation();
        }}
      />
      <IconButton icon={ChevronUp} label="Plus haut (Entrée)" isFilled={false} onClick={() => face.find(search, "up")} />
      <IconButton icon={ChevronDown} label="Plus bas (Maj Entrée)" isFilled={false} onClick={() => face.find(search, "down")} />
      <IconButton icon={X} label="Fermer" isFilled={false} onClick={close} />
    </div>
  );
}
