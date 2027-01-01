import { type CSSProperties, type KeyboardEvent, type PointerEvent, type ReactNode, useLayoutEffect, useRef, useState } from "react";
import { Steps } from "../../design/controls.tsx";
import { useMachine } from "../context.ts";
import { FoundArea, MarkOf } from "../marks.tsx";
import type { AnyOption } from "../option.ts";
import styles from "./hardware.module.css";
import { balance, barOf, figure, given, guaranteeing, leftAfter, type PieceKind, type Portion, pulled, reachOf, readAmount, stepped, type Supply } from "./share.ts";

/** How much of its host a machine gets. @param aside what else there is to say about the figure, next to it */
export function ShareEditor({ option, options = [option], supply, color, portion, set, aside }: { option: AnyOption; options?: AnyOption[]; supply: Supply; color: string; portion: Portion; set: (portion: Portion) => void; aside?: ReactNode }) {
  const left = leftAfter(supply, portion.amount), [least, most] = reachOf(supply, portion);
  return (
    <FoundArea options={options}>
      <div className={styles.column} style={{ gap: 14 }}>
        <div className={styles.figure}>
          <FigureField label={option.title} shown={figure(supply.good, portion.amount)} read={text => readAmount(supply, text, portion.amount)} set={amount => set(given(supply, portion, amount))} className={styles.amount!} />
          {/* The buttons only say on which side: the step depends on the amount. */}
          <Steps label={option.title} value={portion.amount} min={least} max={most} set={wanted => set(stepped(supply, portion, wanted > portion.amount ? 1 : -1))} />
          <MarkOf of={option} />
          {aside && <span>{aside}</span>}
          <span>{left !== undefined && balance(supply.good, left, portion.amount === portion.held)}</span>
        </div>
        <ShareBar label={option.title} supply={supply} color={color} portion={portion} set={set} />
      </div>
    </FoundArea>
  );
}

/** A figure that can be typed over, with its unit. Each letter counts at once, Escape puts back what there was. */
export function FigureField({ label, shown, read, set, className = styles.small! }: { label: string; shown: string; read: (text: string) => number | undefined; set: (amount: number) => void; className?: string }) {
  const [typed, setTyped] = useState<string>(), before = useRef(shown);
  const keep = (event: KeyboardEvent<HTMLInputElement>) => {
    if (event.key === "Escape") {
      const amount = read(before.current);
      if (amount !== undefined) set(amount);
      setTyped(undefined);
    }
    if (event.key === "Enter" || event.key === "Escape") event.currentTarget.blur();
  };
  return (
    <input
      type="text" aria-label={label} className={className} autoComplete="off" value={typed ?? shown} aria-invalid={typed !== undefined && read(typed) === undefined}
      onFocus={event => { before.current = shown; event.currentTarget.select(); }} onBlur={() => setTyped(undefined)} onKeyDown={keep}
      onChange={event => {
        const amount = read(event.target.value);
        setTyped(event.target.value);
        if (amount !== undefined) set(amount);
      }}
    />
  );
}

/** Made to be seen rather than read: the colour of a warning would be brown in the light, as large as a piece of the bar. */
const amber = "light-dark(#e7a93a, #e5b344)";
const inkOf = (kind: PieceKind, color: string) => (kind === "kept" ? color : kind === "lent" ? `color-mix(in oklab, ${color}, var(--block))` : amber);

/** A whole host on one line: what this machine has of it, what nobody has, and what the others have been given. Pulling the edge gives more or takes back. */
function ShareBar({ label, supply, color, portion, set }: { label: string; supply: Supply; color: string; portion: Portion; set: (portion: Portion) => void }) {
  const { machine } = useMachine(), box = useRef<HTMLDivElement>(null), [width, setWidth] = useState(0);
  /** What the hand has taken hold of. @property offset from the pointer to the handle: a pull that starts beside it does not make it jump */
  const [hold, setHold] = useState<{ handle: "edge" | "guarantee"; offset: number; span: number; start: number; hasMoved: boolean }>();
  useLayoutEffect(() => {
    const watcher = new ResizeObserver(([entry]) => entry && setWidth(entry.contentRect.width));
    if (box.current) watcher.observe(box.current);
    return () => watcher.disconnect();
  }, [supply.total === undefined]);
  if (supply.total === undefined) return null;
  const bar = barOf(supply, portion, width, hold?.span);

  const across = (event: PointerEvent<HTMLDivElement>) => event.clientX - event.currentTarget.getBoundingClientRect().left;
  const grab = (event: PointerEvent<HTMLDivElement>) => {
    if (!bar || event.button !== 0) return;
    event.currentTarget.setPointerCapture(event.pointerId);
    const x = across(event), isGuarantee = bar.guarantee !== undefined && Math.abs(x - bar.guarantee) < 12 && Math.abs(x - bar.guarantee) < Math.abs(x - bar.edge);
    setHold({ handle: isGuarantee ? "guarantee" : "edge", offset: (isGuarantee ? bar.guarantee! : bar.edge) - x, span: bar.span, start: x, hasMoved: false });
  };
  const pull = (event: PointerEvent<HTMLDivElement>) => {
    const x = across(event);
    if (!hold || !bar || (!hold.hasMoved && Math.abs(x - hold.start) < 3)) return;
    if (!hold.hasMoved) setHold({ ...hold, hasMoved: true });
    const wanted = bar.amountAt(x + hold.offset), next = hold.handle === "edge" ? pulled(supply, portion, wanted, bar.span) : guaranteeing(supply, portion, wanted);
    if (next.amount !== portion.amount || next.guaranteed !== portion.guaranteed) set(next);
  };
  const letGo = (event: PointerEvent<HTMLDivElement>) => {
    const x = across(event);
    // A mere click may take what nobody has. Anything else, that somebody would lose, has to be pulled.
    if (hold && !hold.hasMoved && bar?.free && x >= bar.free.start && x <= bar.free.end) set(pulled(supply, portion, bar.amountAt(x), bar.span));
    setHold(undefined);
  };
  const press = (event: KeyboardEvent) => {
    const direction = { ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1 }[event.key] as 1 | -1 | undefined;
    if (!direction) return;
    event.preventDefault();
    set(stepped(supply, portion, direction));
  };
  const at = ({ start, end }: { start: number; end: number }, ink?: string, more = {}) => ({ left: start, width: Math.max(0, end - start), ...(ink ? { "--ink-of": ink } : {}), ...more }) as CSSProperties;
  return (
    <div ref={box} className={styles.share} role="slider" tabIndex={0} aria-label={label} aria-valuenow={portion.amount} aria-valuetext={figure(supply.good, portion.amount)} onPointerDown={grab} onPointerMove={pull} onPointerUp={letGo} onPointerCancel={() => setHold(undefined)} onKeyDown={press}>
      {bar && (
        <>
          <div className={styles.bar}>
            {bar.free && <div className={styles.strokes} style={at(bar.free, "var(--track)")} />}
            {bar.leaving && <div className={styles.strokes} style={at(bar.leaving, `color-mix(in oklab, ${color} 60%, var(--block))`)} />}
            {bar.neighbours.map(({ name, detail, ...stretch }) => <div key={name} className={styles.neighbour} style={at(stretch)} title={detail}>{hasRoom(name, stretch.end - stretch.start, 16, 6.6) && <span>{name}</span>}</div>)}
            {bar.pieces.map(({ kind, held, ...stretch }, rank) => (
              <div key={kind} className={styles.own} style={at(stretch, inkOf(kind, color), { "--held": Number.isFinite(held) ? `${Math.max(0, held)}px` : "100%" })}>
                {rank === 0 && held > 60 && hasRoom(machine.name, Math.min(held, stretch.end - stretch.start), 28, 7.4) && <span>{machine.name}</span>}
              </div>
            ))}
            {bar.guarantee !== undefined && <i className={styles.guarantee} style={{ left: bar.guarantee }} />}
            <i style={{ left: bar.edge }} />
          </div>
          <div className={styles.scale}>{bar.marks.map(({ at, label, isEnd }) => <span key={at} className={at > width - 1 ? styles.end : undefined} style={{ left: at }}>{label ?? (isEnd ? "" : "\u00A0")}</span>)}</div>
        </>
      )}
    </div>
  );
}

/** Rather nothing than half a name. */
const hasRoom = (name: string, width: number, margin: number, letter: number) => name.length * letter + margin < width;
