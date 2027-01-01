import { Check, ChevronRight, type LucideIcon, Minus, Plus } from "lucide-react";
import { type CSSProperties, type InputHTMLAttributes, type ReactNode, useId, useRef, useState } from "react";
import styles from "./controls.module.css";
import { IconTile } from "./parts.tsx";

export type Choice<Value extends string = string> = { value: Value; title: string };

/** On or off. */
export const Switch = ({ label, isOn, set, disabled }: { label: string; isOn: boolean; set: (isOn: boolean) => void; disabled?: boolean | undefined }) => (
  <button type="button" role="switch" aria-label={label} aria-checked={isOn} disabled={disabled} className={styles.switch} onClick={() => set(!isOn)} />
);

type EntryProps = Omit<InputHTMLAttributes<HTMLInputElement>, "onChange" | "value"> & { label: string; value: string; set: (value: string) => void; isRefused?: boolean | undefined; after?: ReactNode; isCode?: boolean };

/** A field to type in. One that is refused turns red, and the window around it waits for it: see `Sheet`. */
export function TextField({ label, value, set, isRefused = false, after, isCode, style, ...rest }: EntryProps) {
  return (
    <div className={`${styles.field} ${isCode ? styles.code : ""}`} style={style}>
      <input type="text" aria-label={label} autoComplete="off" spellCheck={false} value={value} aria-invalid={isRefused} onChange={event => set(event.target.value)} {...rest} />
      {after}
    </div>
  );
}

/** One that says underneath why what is typed will not do. @param flaw empty when there is nothing wrong */
export const CheckedField = ({ flaw, ...field }: Omit<EntryProps, "isRefused"> & { flaw: string | undefined }) => (
  <div className={styles.checked}>
    <TextField isRefused={!!flaw} {...field} />
    {flaw && <small role="alert">{flaw}</small>}
  </div>
);

/** Several lines. */
export const Paragraph = ({ label, value, set, isRefused = false, isCode, ...rest }: { label: string; value: string; set: (value: string) => void; isRefused?: boolean; isCode?: boolean; placeholder?: string; rows?: number; autoFocus?: boolean }) => (
  <textarea aria-label={label} spellCheck={false} value={value} aria-invalid={isRefused} className={`${styles.paragraph} ${isCode ? styles.code : ""}`} onChange={event => set(event.target.value)} {...rest} />
);

const written = (value: number | null) => (value === null ? "" : value.toLocaleString("fr-FR", { useGrouping: false, maximumFractionDigits: 6 }));

type NumberProps = { label: string; value: number | null; set: (value: number | null) => void; unit?: string; min?: number; max?: number; isWhole?: boolean; placeholder?: string; canBeEmpty?: boolean; width?: number | "100%"; disabled?: boolean; autoFocus?: boolean };

/** A number and its unit. Every digit counts at once. One that is not allowed turns the field red and changes nothing. */
export function NumberField({ label, value, set, unit, min = 0, max = 1e9, isWhole = true, placeholder = "", canBeEmpty = true, width = 118, ...rest }: NumberProps) {
  // What is typed stays as it is, for as long as it says the value or nothing that counts.
  const [typing, setTyping] = useState<{ text: string; given: number | null }>(), held = typing && typing.given === value ? typing.text : written(value);
  const read = (text: string): number | null | undefined => {
    const typed = text.replace(/\s/g, "").replace(",", ".");
    if (!typed) return canBeEmpty ? null : undefined;
    const number = /^\d*\.?\d*$/.test(typed) && (!isWhole || !typed.includes(".")) ? Number(typed) : Number.NaN;
    return number >= min && number <= max ? number : undefined;
  };
  const type = (text: string) => {
    const number = read(text);
    setTyping({ text, given: number === undefined ? value : number });
    if (number !== undefined && number !== value) set(number);
  };
  return (
    <div className={`${styles.field} ${styles.number}`} style={{ width }}>
      <input type="text" inputMode="decimal" aria-label={label} autoComplete="off" value={held} placeholder={placeholder} aria-invalid={read(held) === undefined} onChange={event => type(event.target.value)} onBlur={() => setTyping(undefined)} {...rest} />
      {unit && held && <span>{unit}</span>}
    </div>
  );
}

/** One of a list too long to show. A value nobody foresaw is shown as it is rather than hidden. */
export function Picker<Value extends string>({ label, value, choices, set, width, disabled, groups }: { label: string; value: Value; choices: readonly Choice<Value>[]; set: (value: Value) => void; width?: number | string; disabled?: boolean | undefined; groups?: readonly { title: string; choices: readonly Choice<Value>[] }[] }) {
  const all = groups ? groups.flatMap(({ choices }) => choices) : choices, item = (choice: Choice<Value>) => <option key={choice.value} value={choice.value}>{choice.title}</option>;
  return (
    <select aria-label={label} className={styles.picker} style={{ width }} value={value} disabled={disabled} onChange={event => set(event.target.value as Value)}>
      {/* The chosen one is copied in there. */}
      <button type="button">{createSelected()}</button>
      {!all.some(choice => choice.value === value) && item({ value, title: value || "–" })}
      {groups ? groups.map(({ title, choices }) => <optgroup key={title} label={title}>{choices.map(item)}</optgroup>) : choices.map(item)}
    </select>
  );
}

const SelectedContent = "selectedcontent" as unknown as "span";
const createSelected = () => <SelectedContent />;

/** Any number of short values, each on or off. */
export const Toggles = ({ label, choices, values, set }: { label: string; choices: readonly Choice[]; values: readonly string[]; set: (values: string[]) => void }) => (
  <div role="group" aria-label={label} className={styles.toggles}>
    {choices.map(({ value, title }) => {
      const isOn = values.includes(value), Mark = isOn ? Check : Plus;
      return (
        <button key={value} type="button" role="checkbox" aria-checked={isOn} onClick={() => set(isOn ? values.filter(other => other !== value) : [...values, value])}>
          <Mark size={11} strokeWidth={3} aria-hidden />
          {title}
        </button>
      );
    })}
  </div>
);

export type Card<Value extends string = string> = Choice<Value> & { detail?: string | undefined; picture: ReactNode; isOff?: boolean; help?: string };

/** A choice worth a picture: what it looks like above, its name below, a ring when it is the one. */
export const ChoiceCards = <Value extends string>({ label, cards, value, set, narrowest = 136 }: { label: string; cards: readonly Card<Value>[]; value: Value | undefined; set: (value: Value) => void; narrowest?: number }) => (
  <div role="radiogroup" aria-label={label} className={styles.cards} style={{ "--narrowest": `${narrowest}px` } as CSSProperties}>
    {cards.map(card => (
      <button key={card.value} type="button" role="radio" aria-checked={card.value === value} disabled={card.isOff} title={card.help} className={styles.card} onClick={() => set(card.value)}>
        <div aria-hidden>{card.picture}</div>
        <span>
          <span className={styles.named}>
            <b>{card.title}</b>
            {card.detail && <small>{card.detail}</small>}
          </span>
          <Check size={15} strokeWidth={3} aria-hidden />
        </span>
      </button>
    ))}
  </div>
);

/** Less and more, one step at a time. */
export const Steps = ({ label, value, set, step = 1, min, max }: { label: string; value: number; set: (value: number) => void; step?: number; min: number; max: number }) => (
  <div className={styles.steps}>
    <button type="button" aria-label={`Moins de ${label.toLowerCase()}`} disabled={value <= min} onClick={() => set(Math.max(min, value - step))}><Minus size={14} strokeWidth={2.4} /></button>
    <button type="button" aria-label={`Plus de ${label.toLowerCase()}`} disabled={value >= max} onClick={() => set(Math.min(max, value + step))}><Plus size={14} strokeWidth={2.4} /></button>
  </div>
);

/** A symbol to press. Its name shows when the pointer rests on it. */
export const IconButton = ({ icon: Icon, label, isFilled = true, ...rest }: { icon: LucideIcon; label: string; isFilled?: boolean; onClick?: () => void; disabled?: boolean | undefined; style?: CSSProperties; popoverTarget?: string }) => (
  <button type="button" aria-label={label} title={label} className={`${styles.iconButton} ${isFilled ? styles.filled : ""}`} {...rest}>
    <Icon size={16} strokeWidth={2} aria-hidden />
  </button>
);

/** A question and its answer on one line, in a window. */
export const AnswerRow = ({ icon, tint, title, help, children }: { icon: LucideIcon; tint?: string | undefined; title: string; help?: string; children: ReactNode }) => (
  <div className={styles.answer} title={help}>
    <IconTile icon={icon} tint={tint} side={30} />
    <b>{title}</b>
    {children}
  </div>
);

/** A question above its answer. */
export function Titled({ title, children }: { title: string; children: ReactNode | ((id: string) => ReactNode) }) {
  const id = useId();
  return (
    <div className={styles.titled} role="group" aria-labelledby={id}>
      <h3 id={id}>{title}</h3>
      {typeof children === "function" ? children(id) : children}
    </div>
  );
}

/** Two questions side by side. */
export const Pair = ({ children }: { children: ReactNode }) => <div className={styles.pair}>{children}</div>;
/** Two in a row, for as many rows as it takes. */
export const FieldGrid = ({ children }: { children: ReactNode }) => <div className={styles.fields}>{children}</div>;

/** What is rarely touched, under one plain row until it is wanted. @param used those that are not as usual: their names show while it is folded. */
export function Advanced({ used = [], isWanted = false, children }: { used?: string[]; isWanted?: boolean; children: ReactNode }) {
  const [isOpen, setOpen] = useState(false), isShown = isOpen || isWanted, place = useRef<HTMLDivElement>(null);
  const toggle = () => {
    setOpen(!isShown);
    if (!isShown) requestAnimationFrame(() => place.current?.scrollIntoView({ block: "nearest", behavior: "smooth" }));
  };
  return (
    <div ref={place} className={styles.fold}>
      <button type="button" aria-expanded={isShown} onClick={toggle}>
        Avancé
        <ChevronRight size={13} strokeWidth={2.5} aria-hidden />
        {!isShown && used.length > 0 && <span>{used.join(", ")}</span>}
      </button>
      {isShown && <div>{children}</div>}
    </div>
  );
}
