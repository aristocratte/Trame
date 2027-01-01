import { ChartLine } from "lucide-react";
import { Segments } from "../design/buttons.tsx";
import { Block, Empty, Explanation } from "../design/parts.tsx";
import type { Span } from "../proxmox/history.ts";
import { explain } from "../servers/refusal.ts";
import { HistoryChart } from "./HistoryChart.tsx";
import type { History } from "./history.ts";
import { type Metric, measures } from "./metric.ts";
import { reaches, spans } from "./span.ts";

const choices = spans.map(value => ({ value, title: reaches[value].title }));

type Props = {
  metric: Metric;
  history: History;
  span: Span;
  chooseSpan: (span: Span) => void;
  /** What is said when nothing was measured. */
  silence?: string;
};

/** One measure over a period to choose. */
export const HistoryBlock = ({ chooseSpan, ...props }: Props) => (
  <Block title={measures[props.metric].title} actions={<Segments label="Période" choices={choices} value={props.span} choose={chooseSpan} />}>
    <Content {...props} />
  </Block>
);

function Content({ metric, history: { trace, failure }, span, silence = "Aucune mesure pour l’instant" }: Omit<Props, "chooseSpan">) {
  const room = { minHeight: 250 };
  if (failure && trace?.span !== span) return <div style={room}><Explanation>{explain(failure)}</Explanation></div>;
  if (!trace) return <div style={room} />;
  if (trace.stretches.length === 0) return <Empty icon={ChartLine} text={silence} />;
  return <HistoryChart metric={metric} trace={trace} isLate={trace.span !== span} />;
}
