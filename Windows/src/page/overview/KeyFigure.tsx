import { Cpu, HardDrive, type LucideIcon, MemoryStick, Network } from "lucide-react";
import type { CSSProperties } from "react";
import { Gauge } from "../design/Gauge.tsx";
import type { Metric } from "../history/metric.ts";
import type { Figure } from "./figure.ts";
import styles from "./overview.module.css";

export const metricWords: Record<Metric, { title: string; icon: LucideIcon }> = {
  processor: { title: "Processeur", icon: Cpu }, memory: { title: "Mémoire", icon: MemoryStick }, network: { title: "Réseau", icon: Network }, disk: { title: "Disque", icon: HardDrive },
};
const metrics = Object.keys(metricWords) as Metric[];

/** What there is now, one tile for each measure. The one chosen is drawn below over time. */
export const KeyFigures = ({ figureOf, chosen, choose }: { figureOf: (metric: Metric) => Figure; chosen: Metric; choose: (metric: Metric) => void }) => (
  <div className={styles.figures}>
    {metrics.map(metric => <KeyFigure key={metric} metric={metric} figure={figureOf(metric)} isChosen={metric === chosen} choose={() => choose(metric)} />)}
  </div>
);

/** Its name on the frame, the value and its share inside. */
function KeyFigure({ metric, figure, isChosen, choose }: { metric: Metric; figure: Figure; isChosen: boolean; choose: () => void }) {
  const { title, icon: Icon } = metricWords[metric];
  return (
    <button type="button" className={styles.figure} aria-pressed={isChosen} title={figure.reference} style={{ "--color": `var(--${metric})` } as CSSProperties} onClick={choose}>
      <span className={styles.label}>
        <Icon size={15} strokeWidth={1.9} aria-hidden />
        {title}
      </span>
      <span className={styles.value}>
        <strong>{figure.value}</strong>
        <div style={figure.share === undefined ? { visibility: "hidden" } : undefined}>
          <Gauge reading={figure.share ?? 0} color={`var(--${metric})`} />
        </div>
        <span>{figure.note}</span>
      </span>
    </button>
  );
}
