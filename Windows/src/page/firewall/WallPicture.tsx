import type { LucideIcon } from "lucide-react";
import { useEffect, useRef } from "react";
import type { Direction } from "../proxmox/firewall.ts";
import { Segments } from "../design/buttons.tsx";
import styles from "./firewall.module.css";
import { allVerdicts, directions, exceptionsIn, freePassage, type Passage, summaryOf, type Verdict, verdictHelp, verdicts } from "./rules.ts";

const isDark = window.matchMedia("(prefers-color-scheme: dark)");

/** What arrives on the left, the wall, and what goes on to the right: a row for what the rules are about, one for the rest. It goes on, dies before the wall, or is sent back by it. */
export function WallPicture({ isOn, passage, from: From, to: To }: { isOn: boolean; passage: Passage; from: LucideIcon; to: LucideIcon }) {
  const canvas = useRef<HTMLCanvasElement>(null), rest: Verdict = isOn ? passage.rest : "ACCEPT", rows: Verdict[] = isOn && exceptionsIn(passage) ? [passage.rest === "ACCEPT" ? "DROP" : "ACCEPT", rest] : [rest];
  useEffect(() => {
    const own = canvas.current!, draw = () => {
      const context = own.getContext("2d"), scale = window.devicePixelRatio, { width: room, height: tall } = own.getBoundingClientRect(), css = getComputedStyle(own), ink = (name: string) => { own.style.color = `var(--${name})`; return css.color; };
      if (!context || !room) return;
      [own.width, own.height] = [Math.round(room * scale), Math.round(tall * scale)];
      const whole = (size: number) => Math.max(1, Math.round(size * scale)), pitch = whole(5), width = whole(2.5), count = Math.floor((own.width + pitch - width) / pitch), wall = Math.round(count * 0.62), height = whole(9), inks = { network: ink("network"), track: ink("track"), danger: ink("danger"), accent: ink("accent") };
      rows.forEach((verdict, row) => {
        const middle = own.height / 2 + (rows.length > 1 ? (row - 0.5) * whole(18) : 0);
        for (let stroke = 0; stroke < count; stroke += 1) {
          const distance = wall - stroke, size = verdict === "DROP" && distance > 0 ? height * (1 - Math.max(0, 1 - distance / 9)) : height;
          if (stroke === wall || size < 1) continue;
          context.fillStyle = distance < 0 ? (verdict === "ACCEPT" ? inks.network : inks.track) : verdict === "REJECT" && distance < 6 ? inks.danger : inks.network;
          context.beginPath();
          context.roundRect(stroke * pitch, Math.round(middle - size / 2), width, Math.round(size), scale);
          context.fill();
        }
      });
      if (isOn) {
        context.fillStyle = inks.accent;
        context.beginPath();
        context.roundRect(wall * pitch - whole(0.75), 0, whole(4), own.height, whole(2));
        context.fill();
      }
    };
    draw();
    const watcher = new ResizeObserver(draw);
    watcher.observe(own);
    isDark.addEventListener("change", draw);
    return () => { watcher.disconnect(); isDark.removeEventListener("change", draw); };
  }, [isOn, rows.join()]);
  return (
    <div className={styles.wall} aria-hidden>
      <From size={17} strokeWidth={1.8} />
      <canvas ref={canvas} />
      <To size={17} strokeWidth={1.8} />
    </div>
  );
}

/** What gets through in one direction, and what becomes of the rest. */
export function PassageTile({ direction, isOn, passage: told, from, to, policy, set, among = allVerdicts }: { direction: Exclude<Direction, "group">; isOn: boolean; passage: Passage; from: LucideIcon; to: LucideIcon; policy: string; set: (policy: Verdict) => void; among?: Verdict[] }) {
  const passage = isOn ? told : freePassage, { title, icon: Icon } = directions[direction];
  return (
    <section className={styles.tile}>
      <header><Icon size={14} strokeWidth={2} aria-hidden /><span>{title}</span></header>
      <div>
        <strong title={summaryOf(passage, Number.POSITIVE_INFINITY)}>{summaryOf(passage, 3)}</strong>
        <WallPicture isOn={isOn} passage={passage} from={from} to={to} />
        {/* What is chosen before the firewall is on only counts once it is. */}
        <footer title={verdictHelp}>
          {isOn ? "Le reste est" : "Le reste sera"}
          <Segments label={`Le reste, ${title.toLowerCase()}`} choices={among.map(verdict => ({ value: verdict, title: verdicts[verdict].outcome }))} value={policy as Verdict} choose={set} />
        </footer>
      </div>
    </section>
  );
}
