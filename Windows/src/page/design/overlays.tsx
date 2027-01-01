import { type LucideIcon, MoreHorizontal, X } from "lucide-react";
import { createContext, type CSSProperties, type FormEvent, type KeyboardEvent, type ReactNode, useContext, useEffect, useId, useLayoutEffect, useRef } from "react";
import { createPortal } from "react-dom";
import { Button } from "./buttons.tsx";
import { IconButton } from "./controls.tsx";
import styles from "./overlays.module.css";
import { IconTile } from "./parts.tsx";

/** A name for what something hangs from. */
const useAnchor = () => `--${useId().replace(/[^a-z0-9]/gi, "")}`;

type PopoverProps = { anchor: string; isOpen: boolean; close: () => void; className?: string | undefined; fromLeft?: boolean; children: ReactNode; onKeyDown?: (event: KeyboardEvent<HTMLDivElement>) => void; role?: string };

/** Something small that opens beside what was pressed, and closes as soon as something else is. */
export function Popover({ anchor, isOpen, close, className = "", fromLeft, children, ...rest }: PopoverProps) {
  const box = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => {
    if (isOpen && !box.current?.matches(":popover-open")) box.current?.showPopover();
    if (!isOpen && box.current?.matches(":popover-open")) box.current.hidePopover();
  }, [isOpen]);
  return (
    <div ref={box} popover="auto" className={`${styles.popover} ${fromLeft ? styles.fromLeft : ""} ${className}`} style={{ positionAnchor: anchor } as CSSProperties} onToggle={event => event.newState === "closed" && close()} {...rest}>
      {isOpen && children}
    </div>
  );
}

/** Something that cannot be taken back, or that cuts somebody off: it is asked once. */
export type Question = { text: string; consequence?: string | undefined; confirmation: string; isHarmless?: boolean; perform: () => void };

export function QuestionPopover({ anchor, question, close, fromLeft }: { anchor: string; question: Question | undefined; close: () => void; fromLeft?: boolean }) {
  return (
    <Popover anchor={anchor} isOpen={!!question} close={close} className={styles.question} {...(fromLeft ? { fromLeft } : {})}>
      {question && (
        <>
          <h2>{question.text}</h2>
          {question.consequence && <p>{question.consequence}</p>}
          <footer>
            <Button onClick={close}>Annuler</Button>
            <Button weight={question.isHarmless ? "primary" : "danger"} autoFocus onClick={() => { close(); question.perform(); }}>{question.confirmation}</Button>
          </footer>
        </>
      )}
    </Popover>
  );
}

/** What hangs from a button: a question, a menu. */
export function Anchored({ children }: { children: (anchor: string, style: CSSProperties) => ReactNode }) {
  const anchor = useAnchor();
  return children(anchor, { anchorName: anchor } as CSSProperties);
}

export type MenuItem = { title: string; icon?: LucideIcon; shortcut?: string | undefined; isOff?: boolean | undefined; /** Why it cannot be chosen now. */ help?: string | undefined; isDangerous?: boolean; choose: () => void };

/** The usual « … ». */
export function MoreMenu({ label, families, isFilled = true, icon = MoreHorizontal }: { label: string; families: MenuItem[][]; isFilled?: boolean; icon?: LucideIcon }) {
  const anchor = useAnchor(), menu = useId();
  return (
    <>
      <IconButton icon={icon} label={label} isFilled={isFilled} style={{ anchorName: anchor } as CSSProperties} popoverTarget={menu} />
      <NativeMenu id={menu} anchor={anchor} families={families} />
    </>
  );
}

/** Opened by the button that names it, without anybody having to remember that it is. */
export function NativeMenu({ id, anchor, families, fromLeft }: { id: string; anchor: string; families: MenuItem[][]; fromLeft?: boolean }) {
  const move = (event: KeyboardEvent<HTMLDivElement>) => {
    const step = { ArrowDown: 1, ArrowUp: -1 }[event.key];
    if (!step) return;
    event.preventDefault();
    const items = [...event.currentTarget.querySelectorAll<HTMLElement>("button:not(:disabled)")], at = items.indexOf(document.activeElement as HTMLElement);
    items.at(at < 0 && step < 0 ? -1 : (at + step) % items.length)?.focus();
  };
  return (
    <div id={id} popover="auto" role="menu" className={`${styles.popover} ${styles.menu} ${fromLeft ? styles.fromLeft : ""}`} style={{ positionAnchor: anchor } as CSSProperties} onKeyDown={move}>
      {families.filter(family => family.length).map((family, rank) => (
        <div key={rank}>
          {family.map(({ title, icon: Icon, shortcut, isOff, help, isDangerous, choose }) => (
            <button key={title} type="button" role="menuitem" disabled={isOff} title={help} className={isDangerous ? styles.danger : ""} onClick={event => { event.currentTarget.closest<HTMLElement>("[popover]")?.hidePopover(); choose(); }}>
              {Icon && <Icon size={15} strokeWidth={1.9} aria-hidden />}
              {title}
              {shortcut && <kbd>{shortcut}</kbd>}
            </button>
          ))}
        </div>
      ))}
    </div>
  );
}

const SheetDepth = createContext(0);

type SheetProps = {
  icon: LucideIcon;
  title: string;
  /** Without one there is nothing to decide: it is read, then closed. */
  confirmation?: string | undefined;
  /** For what is told this once, in place of « Fermer »: a key pressed by mistake would lose it, so that nothing else closes it. */
  acknowledgement?: string;
  isReady?: boolean;
  isDangerous?: boolean;
  width?: number;
  close: () => void;
  /** It closes first. Return `false` to keep it open. */
  confirm?: () => void | boolean;
  /** At the other end of the buttons: what can be done instead. */
  aside?: ReactNode;
  children: ReactNode;
};

/** A window over the page, for something that takes several answers. Its button waits for as long as a field of it is red. */
export function Sheet({ icon, title, confirmation, acknowledgement, isReady = true, isDangerous, width = 560, close, confirm, aside, children }: SheetProps) {
  const dialog = useRef<HTMLDialogElement>(null), depth = useContext(SheetDepth);
  useEffect(() => {
    dialog.current?.showModal();
    // The first thing to answer, rather than the button that closes.
    (dialog.current?.querySelector<HTMLElement>("[autofocus], form > div :is(input, textarea, select):not(:disabled)") ?? dialog.current)?.focus();
  }, []);
  const send = (event: FormEvent) => {
    event.preventDefault();
    event.stopPropagation();
    const refused = dialog.current?.querySelector<HTMLElement>('[aria-invalid="true"]');
    if (refused) return refused.focus();
    if (!confirmation) return close();
    if (isReady && confirm?.() !== false) close();
  };
  return createPortal(
    <SheetDepth value={depth + 1}>
      <dialog ref={dialog} tabIndex={-1} className={styles.sheet} style={{ "--width": `${width}px` } as CSSProperties} aria-label={title} onCancel={event => event.target === dialog.current && (event.preventDefault(), acknowledgement || close())}>
        <form onSubmit={send} noValidate>
          <header>
            <IconTile icon={icon} side={34} />
            <h2>{title}</h2>
            {!acknowledgement && <IconButton icon={X} label="Fermer" isFilled={false} onClick={close} />}
          </header>
          <div>{children}</div>
          <footer>
            <div>{aside}</div>
            {confirmation ? (
              <>
                <Button onClick={close}>Annuler</Button>
                <Button type="submit" weight={isDangerous ? "danger" : "primary"} disabled={!isReady} className={styles.confirm}>{confirmation}</Button>
              </>
            ) : (
              <Button type="submit" weight={acknowledgement ? "primary" : "secondary"}>{acknowledgement ?? "Fermer"}</Button>
            )}
          </footer>
        </form>
      </dialog>
    </SheetDepth>,
    document.body,
  );
}

/** What waits for a decision. It floats above the page until that is settled. */
export const FloatingBar = ({ children }: { children: ReactNode }) => <div role="status" className={styles.floating}>{children}</div>;
