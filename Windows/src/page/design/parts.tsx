import { type LucideIcon, TriangleAlert } from "lucide-react";
import type { CSSProperties, ReactNode } from "react";
import mark from "./mark.svg";
import styles from "./parts.module.css";

const tinted = (tint: string | undefined, more = {}) => ({ ...(tint ? { "--tint": tint } : {}), ...more }) as CSSProperties;

/** A named part of a page, on its own surface. */
export function Block({ title, count, actions, children }: { title: string; count?: ReactNode; actions?: ReactNode; children: ReactNode }) {
  return (
    <section className={styles.block}>
      <div className={styles.head}>
        <h2>{title}</h2>
        {count !== undefined && <span className={styles.count}>{count}</span>}
        {actions && <div className={styles.aside}>{actions}</div>}
      </div>
      {children}
    </section>
  );
}

export const Rows = ({ children }: { children: ReactNode }) => <div className={styles.rows}>{children}</div>;

/** What something is, in a symbol on a small square. Its colour says how it goes, grey when there is nothing to say. */
export function IconTile({ icon: Icon, tint, side = 32 }: { icon: LucideIcon; tint?: string | undefined; side?: number }) {
  return (
    <span aria-hidden className={`${styles.tile} ${tint ? styles.tinted : ""}`} style={tinted(tint, { "--side": `${side}px` })}>
      <Icon size={side * 0.5} strokeWidth={1.9} />
    </span>
  );
}

/** The app itself, beside what it talks to. */
export const AppTile = ({ side = 32 }: { side?: number }) => (
  <span aria-hidden className={`${styles.tile} ${styles.app}`} style={{ "--side": `${side}px` } as CSSProperties} dangerouslySetInnerHTML={{ __html: mark }} />
);

/** A state said in words, led by its colour. */
export const StateText = ({ text, tint }: { text: string; tint: string }) => <span className={styles.state} style={tinted(tint)}>{text}</span>;

/** What the page is about, how it is, and what can be done to it as a whole. The same place on every page. */
export function PageHeader({ tile, title, state, facts, children }: { tile: ReactNode; title: string; state?: { text: string; tint: string } | undefined; facts: (string | undefined)[]; children?: ReactNode }) {
  return (
    <header className={styles.header}>
      {tile}
      <div className={styles.named}>
        <div className={styles.title}>
          <h1>{title}</h1>
          {state && <StateText {...state} />}
        </div>
        <div className={styles.facts}>{facts.filter(Boolean).map(fact => <span key={fact}>{fact}</span>)}</div>
      </div>
      <div className={styles.commands}>{children}</div>
    </header>
  );
}

/** A name and its value, in a list of facts. */
export const Fact = ({ icon: Icon, title, help, children }: { icon: LucideIcon; title: string; help?: string; children: ReactNode }) => (
  <div className={styles.fact} title={help}>
    <Icon size={15} strokeWidth={1.75} aria-hidden />
    <dt>{title}</dt>
    <dd>{children}</dd>
  </div>
);

/** One thing in a list: what it is, what it is made of, and what can be done to it. */
export function ListRow({ icon, tint, title, detail, children }: { icon: LucideIcon; tint?: string; title: string; detail: string; children?: ReactNode }) {
  return (
    <div className={styles.line}>
      <IconTile icon={icon} tint={tint} />
      <div className={styles.words}>
        <span>{title}</span>
        <span>{detail}</span>
      </div>
      <div className={styles.actions}>{children}</div>
    </div>
  );
}

/** What went wrong, where it did. */
export const Explanation = ({ children }: { children: string }) => (
  <p role="alert" className={styles.explanation}>
    <TriangleAlert size={14} aria-hidden />
    {children}
  </p>
);

/** Where something would be, when there is nothing. */
export const Empty = ({ icon: Icon, text, children }: { icon: LucideIcon; text: string; children?: ReactNode }) => (
  <div className={styles.empty}>
    <Icon size={26} strokeWidth={1.5} aria-hidden />
    <span>{text}</span>
    {children}
  </div>
);
