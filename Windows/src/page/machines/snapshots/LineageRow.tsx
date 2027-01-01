import type { ReactNode } from "react";
import type { Line } from "./lineage.ts";
import styles from "./snapshots.module.css";

const side = 32, pitch = 44, turn = 12, middle = 12 + side / 2;
const across = (lane: number) => lane * pitch + side / 2;

type Props = {
  lane?: number;
  laneCount: number;
  arriving?: Line[];
  leaving?: Line | undefined;
  passing?: Line[];
  /** How close to the middle of the tile the lines come. */
  reach?: number;
  /** In a square of 32 points. */
  tile: ReactNode;
  children: ReactNode;
};

/** Something that happened to a machine: its tile on the line, and what there is to say about it. */
export function LineageRow({ lane = 0, laneCount, arriving = [], leaving, passing = [], reach = side / 2 + 6, tile, children }: Props) {
  const x = across(lane), look = ({ isPast }: Line) => (isPast ? styles.past : undefined);
  return (
    <div className={styles.row}>
      <div className={styles.rail} style={{ width: across(laneCount - 1) + side / 2 }}>
        <svg aria-hidden>
          <title>Filiation</title>
          {passing.map(line => <line key={line.lane} x1={across(line.lane)} x2={across(line.lane)} y1="0" y2="100%" className={look(line)} />)}
          {arriving.map(line => {
            const start = across(line.lane);
            return line.lane === lane ? <line key={line.lane} x1={x} x2={x} y1="0" y2={middle - reach} className={look(line)} /> : <path key={line.lane} d={`M${start} 0V${middle - turn}A${turn} ${turn} 0 0 1 ${start - turn} ${middle}H${x + reach}`} className={look(line)} />;
          })}
          {leaving && <line x1={x} x2={x} y1={middle + reach} y2="100%" className={look(leaving)} />}
        </svg>
        <span style={{ left: lane * pitch, top: middle - side / 2 }}>{tile}</span>
      </div>
      {children}
    </div>
  );
}
