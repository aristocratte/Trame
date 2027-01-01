import type { LucideIcon } from "lucide-react";
import type { ButtonHTMLAttributes } from "react";
import styles from "./buttons.module.css";

/** @property weight `primary` is the one thing to do here: never two side by side. `quiet` is plain words until the pointer comes. `danger` is for what is lost for good. */
type Props = ButtonHTMLAttributes<HTMLButtonElement> & { weight?: "primary" | "secondary" | "quiet" | "danger"; isWide?: boolean; icon?: LucideIcon };

export const Button = ({ weight = "secondary", isWide, icon: Icon, className = "", children, ...rest }: Props) => (
  <button type="button" className={`${styles.button} ${styles[weight]} ${isWide ? styles.wide : ""} ${className}`} {...rest}>
    {Icon && <Icon size={15} strokeWidth={2} aria-hidden />}
    {children}
  </button>
);

/** A short choice, all of it in sight. */
export function Segments<Value extends string>({ label, choices, value, choose }: { label: string; choices: { value: Value; title: string }[]; value: Value; choose: (value: Value) => void }) {
  return (
    <div role="radiogroup" aria-label={label} className={`${styles.segments} ${styles.scope}`}>
      {choices.map(choice => (
        <button key={choice.value} type="button" role="radio" aria-checked={choice.value === value} onClick={() => choose(choice.value)}>
          {choice.title}
        </button>
      ))}
      <span aria-hidden className={styles.thumb} />
    </div>
  );
}
