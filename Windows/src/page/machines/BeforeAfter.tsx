import { ArrowRight, type LucideIcon } from "lucide-react";
import type { CSSProperties } from "react";
import { IconTile } from "../design/parts.tsx";
import { machineIcon } from "../words/machines.ts";
import { useMachine } from "./context.ts";
import styles from "./machine.module.css";

type Side = { icon: LucideIcon; title: string; facts: string[] };

/** The machine as it is, and what is about to take its place. What is lost is in red. @param remainder what is not, when that is worth saying */
export function BeforeAfter({ losses, remainder, after }: { losses: string[]; remainder?: string | undefined; after: Side }) {
  const { machine } = useMachine();
  const panel = ({ icon, title, facts }: Side, tint: string, losses: string[] = []) => (
    <div style={{ "--tint": tint } as CSSProperties}>
      <IconTile icon={icon} tint={tint} side={34} />
      <b>{title}</b>
      {losses.map(loss => <em key={loss}>{loss}</em>)}
      {facts.map(fact => <small key={fact}>{fact}</small>)}
    </div>
  );
  return (
    <div className={styles.exchange}>
      {panel({ icon: machineIcon(machine), title: "Maintenant", facts: remainder ? [remainder] : [] }, "var(--danger)", losses)}
      <ArrowRight size={14} strokeWidth={2.4} aria-label="remplacée par" />
      {panel(after, "var(--accent)")}
    </div>
  );
}
