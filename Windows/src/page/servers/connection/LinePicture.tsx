import { CircleHelp, Lock, type LucideIcon, Server as Rack, X } from "lucide-react";
import type { CSSProperties } from "react";
import { Gauge } from "../../design/Gauge.tsx";
import { AppTile, IconTile } from "../../design/parts.tsx";
import styles from "./connection.module.css";

export type LineState = "resting" | "trying" | "broken" | "unsure" | "open";

const looks: Record<Exclude<LineState, "resting" | "trying">, { tint: string; reach: number; icon: LucideIcon }> = {
  broken: { tint: "var(--danger)", reach: 0.5, icon: X },
  unsure: { tint: "var(--warning)", reach: 0.5, icon: CircleHelp },
  open: { tint: "var(--good)", reach: 1, icon: Lock },
};

/** The app, the server, and how far they are from talking to each other. */
export function LinePicture({ state, caption }: { state: LineState; caption: string }) {
  const look = state === "resting" || state === "trying" ? undefined : looks[state], Obstacle = look?.icon;
  return (
    <div className={styles.picture} aria-hidden>
      <AppTile side={52} />
      <div>
        <Gauge reading={state === "trying" ? "working" : (look?.reach ?? 0)} color={look?.tint ?? "var(--accent)"} height={16} />
        {Obstacle && (
          <span className={styles.obstacle} style={{ "--tint": look?.tint } as CSSProperties}>
            <Obstacle size={18} strokeWidth={2.4} />
          </span>
        )}
        <p>{caption}</p>
      </div>
      <IconTile icon={Rack} tint={look?.tint} side={52} />
    </div>
  );
}
