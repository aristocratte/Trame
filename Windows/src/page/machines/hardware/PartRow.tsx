import type { LucideIcon } from "lucide-react";
import type { ReactNode } from "react";
import { Button } from "../../design/buttons.tsx";
import { AnswerRow, Switch } from "../../design/controls.tsx";
import { IconTile } from "../../design/parts.tsx";
import type { Setting } from "../../proxmox/configuration/configuration.ts";
import { useMachine } from "../context.ts";
import { MarkOf } from "../marks.tsx";
import styles from "./hardware.module.css";
import { keep, type Part, presenceOf } from "./part.ts";

type RowProps = { slot: string; icon: LucideIcon; title: string; /** Under the title, one after the other. */ facts: string[]; /** What becomes of it when it is taken away. */ farewell?: string; /** It does not come back. */ isLossy?: boolean; about?: ReactNode; children: ReactNode };

/** Something plugged into a machine, on one line: what it is, a few facts, what can be done to it. Once taken away it stays there, struck out, until that is applied: it can still be kept. */
export function PartRow({ slot, icon, title, facts, farewell = "Sera retiré", isLossy, about, children }: RowProps) {
  const { file, state } = useMachine(), presence = presenceOf(state, slot), isLeaving = presence === "leaving" || presence === "leavingAtRestart";
  return (
    <div className={styles.part} data-leaving={isLeaving}>
      <IconTile icon={icon} tint={presence === "planned" ? "var(--accent)" : undefined} />
      <span title={facts.join("\n")}>
        <b><span>{title}</span><MarkOf of={slot} /></b>
        <small>{facts.join("   ")}</small>
      </span>
      {isLeaving ? (
        <>
          <em data-lossy={isLossy}>{presence === "leaving" ? farewell : `${farewell} au redémarrage`}</em>
          <Button onClick={() => keep(file, state, slot)}>Garder</Button>
        </>
      ) : (
        <>
          {about}
          <div className={styles.commands}>{children}</div>
        </>
      )}
    </div>
  );
}

/** One thing that is on or off, in a window that sets up a part. */
export const PartSwitch = ({ part, set, setting, icon, title, help, isOff }: { part: Part; set: (part: Part) => void; setting: (slot: string) => Setting<boolean>; icon: LucideIcon; title: string; help?: string; isOff?: boolean }) => (
  <AnswerRow icon={icon} title={title} {...(help ? { help } : {})}><Switch label={title} isOn={part.get(setting)} set={isOn => set(part.with(setting, isOn))} disabled={isOff} /></AnswerRow>
);
export const Toggles = ({ children }: { children: ReactNode }) => <div className={styles.toggles}>{children}</div>;
export const Grid = ({ children }: { children: ReactNode }) => <div className={styles.grid}>{children}</div>;
export const InOneRow = ({ children }: { children: ReactNode }) => <div className={styles.three}>{children}</div>;

/** Why a path will not do. An option cannot hold a comma. */
export function pathFlaw(path: string, start = "/"): string | undefined {
  if (!path) return undefined;
  if (!path.startsWith(start)) return start === "/" ? "Un chemin commence par /" : `Un chemin dans ${start}`;
  return path.length <= start.length ? "Le chemin n’est pas complet" : path.includes(",") ? "Sans virgule" : path.split("/").includes("..") ? "Sans .." : undefined;
}
