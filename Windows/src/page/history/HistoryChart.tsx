import { type CSSProperties, type PointerEvent, useLayoutEffect, useRef, useState } from "react";
import { curve, type Point } from "./curve.ts";
import { average, type Line, type Metric, measures, peak } from "./metric.ts";
import { reaches, ticks } from "./span.ts";
import { position, sampleAt, type Trace } from "./trace.ts";
import { useBend } from "./bend.ts";
import styles from "./chart.module.css";

const inColor = (line: Line, more = {}) => ({ "--color": line.color, ...more }) as CSSProperties;

/** The lines of one measure. Pointing at a moment reads it. */
export function HistoryChart({ metric, trace, isLate }: { metric: Metric; trace: Trace; isLate: boolean }) {
  const { title, lines, text, marks } = measures[metric], reach = reaches[trace.span];
  const plot = useRef<HTMLDivElement>(null), size = useSize(plot);
  const [pointed, setPointed] = useState<number>();
  const steps = marks(trace), ceiling = steps.at(-1) || 1, names = steps.map(mark => (mark === 0 ? "0" : text(mark)));

  const place = (at: number, value: number): Point => ({ x: position(trace, at), y: 1 - value / ceiling });
  const shapes = lines.map(line => trace.stretches.map(stretch => stretch.map(sample => place(sample.at, line.value(sample)))));
  // In shares until they are drawn: the plot gets narrower or wider with what is written beside it.
  const drawn = useBend(shapes, `${metric} ${trace.span}`).map(stretches => stretches.map(stretch => stretch.map(({ x, y }) => ({ x: x * size.width, y: y * size.height }))));

  const found = pointed === undefined ? undefined : sampleAt(trace, pointed), moment = found?.at ?? pointed, last = trace.stretches.at(-1)?.at(-1);
  const dots = pointed === undefined ? (trace.isFresh ? last : undefined) : found;
  const point = ({ clientX }: PointerEvent) => {
    const box = plot.current!.getBoundingClientRect(), share = Math.min(1, Math.max(0, (clientX - box.left) / box.width));
    setPointed(trace.start + share * (trace.end - trace.start));
  };

  return (
    <div className={`${styles.chart} ${isLate ? styles.late : ""}`} role="img" aria-label={`${title}, ${reach.title}. ${lines.map(line => `${line.name}, ${text(average(trace, line))} en moyenne, pic à ${text(peak(trace, line))}`).join(". ")}`}>
      <div className={styles.legend}>
        {lines.map(line => (
          <div key={line.name}>
            {lines.length > 1 && <span className={styles.key} style={inColor(line)}>{line.name}</span>}
            <span>Moyenne<b>{text(average(trace, line))}</b></span>
            <span>Pic<b>{text(peak(trace, line))}</b></span>
          </div>
        ))}
      </div>
      <div className={styles.scale}>
        {names.map((name, index) => <span key={name} style={{ top: `${(1 - steps[index]! / ceiling) * 100}%` }}>{name}</span>)}
        {names.map(name => <i key={name}>{name}</i>)}
      </div>
      <div ref={plot} className={styles.plot} onPointerMove={point} onPointerLeave={() => setPointed(undefined)}>
        {steps.map(mark => <hr key={mark} style={{ top: `${(1 - mark / ceiling) * 100}%` }} />)}
        <svg aria-hidden>
          {[...drawn.entries()].reverse().map(([index, stretches]) => {
            const { color } = lines[index]!;
            return stretches.map((points, stretch) => (
              <g key={`${index} ${stretch}`}>
                {index === 0 && points.length > 1 && <path d={`${curve(points)}L${points.at(-1)!.x},${size.height}L${points[0]!.x},${size.height}Z`} fill={color} fillOpacity={0.08} />}
                {/* Measured between two moments off: no line reaches it. */}
                {points.length === 1 ? <circle cx={points[0]!.x} cy={points[0]!.y} r={2} fill={color} /> : <path d={curve(points)} fill="none" stroke={color} strokeWidth={1.75} strokeLinecap="round" strokeLinejoin="round" />}
              </g>
            ));
          })}
        </svg>
        {moment !== undefined && <div className={styles.cursor} style={{ left: `${position(trace, moment) * 100}%` }} />}
        {dots && [...lines].reverse().map(line => {
          const { x, y } = place(dots.at, line.value(dots));
          return <div key={line.name} className={styles.dot} style={inColor(line, { left: `${x * 100}%`, top: `${y * 100}%` })} />;
        })}
        {moment !== undefined && (
          <Follower x={position(trace, moment) * size.width} width={size.width}>
            <span>{reach.moment(moment)}</span>
            {found ? lines.map(line => <span key={line.name}>{lines.length > 1 && <span className={styles.key} style={inColor(line)}>{line.name}</span>}<b>{text(line.value(found))}</b></span>) : <b>Aucune mesure</b>}
          </Follower>
        )}
      </div>
      <div className={styles.hours}>
        {ticks(trace.span, trace.start, trace.end).map(at => <span key={at} style={{ left: `${position(trace, at) * 100}%` }}>{reach.label(at)}</span>)}
      </div>
    </div>
  );
}

/** Centred on a point, as far as the edges allow. */
function Follower({ x, width, children }: { x: number; width: number; children: React.ReactNode }) {
  const label = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => {
    const own = label.current!.offsetWidth;
    label.current!.style.left = `${Math.max(0, Math.min(x - own / 2, width - own))}px`;
  });
  return <div ref={label} className={styles.readout}>{children}</div>;
}

function useSize(element: React.RefObject<HTMLElement | null>): { width: number; height: number } {
  const [size, setSize] = useState({ width: 0, height: 0 });
  useLayoutEffect(() => {
    const watcher = new ResizeObserver(([entry]) => entry && setSize({ width: entry.contentRect.width, height: entry.contentRect.height }));
    watcher.observe(element.current!);
    return () => watcher.disconnect();
  }, [element]);
  return size;
}
