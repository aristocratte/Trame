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

const KeyFigure = ({ metric, figure, isChosen, choose }: { metric: Metric; figure: Figure; isChosen: boolean; choose: () => void }) => (
  <FigureTile {...metricWords[metric]} value={figure.value} note={figure.note} share={figure.share ?? "none"} help={figure.reference} color={`var(--${metric})`} isChosen={isChosen} choose={choose} />
);

type TileProps = {
  title: string; icon: LucideIcon; value: string; note?: string | undefined; help?: string | undefined; color: string; isChosen: boolean; choose: () => void;
  /** 0 to 1. `none` keeps its place empty, and nothing takes none. */
  share?: number | "none" | undefined;
};
/** Something worth knowing at a glance: its name on the frame, the value and its share inside. */
export const FigureTile = ({ title, icon: Icon, value, note, help, share, color, isChosen, choose }: TileProps) => (
  <button type="button" className={styles.figure} aria-pressed={isChosen} title={help} style={{ "--color": color } as CSSProperties} onClick={choose}>
    <span className={styles.label}>
      <Icon size={15} strokeWidth={1.9} aria-hidden />
      {title}
    </span>
    <span className={styles.value}>
      <strong>{value}</strong>
      {share !== undefined && <div style={share === "none" ? { visibility: "hidden" } : undefined}><Gauge reading={share === "none" ? 0 : share} color={color} /></div>}
      <span>{note}</span>
    </span>
  </button>
);
