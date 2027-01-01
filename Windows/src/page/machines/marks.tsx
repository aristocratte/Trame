import { ClockArrowUp, TriangleAlert, X } from "lucide-react";
import { createContext, type ReactNode, useContext, useEffect, useRef, useState } from "react";
import { IconButton } from "../design/controls.tsx";
import { IconTile } from "../design/parts.tsx";
import type { Setting } from "../proxmox/configuration/configuration.ts";
import { MachineContext } from "./context.ts";
import { type Standing, standingOf } from "./file.ts";
import styles from "./machine.module.css";
import type { AnyOption } from "./option.ts";

/** The setting somebody has just asked to see, by its name. */
export const Spotlight = createContext<string | undefined>(undefined);

/** An orange dot for what has been changed and not applied, a clock for what waits for a restart. */
export function ChangeMark({ standing }: { standing: Standing }) {
  if (standing === "edited") return <span className={styles.mark} role="img" aria-label="Modifié" title="Modifié, pas encore appliqué" />;
  return standing === "waiting" ? <span className={styles.waiting} role="img" aria-label="En attente d’un redémarrage" title="Prendra effet au prochain démarrage"><ClockArrowUp size={13} strokeWidth={2} /></span> : null;
}

/** That of one setting, or of an option as a whole: a disk, a card. */
export function MarkOf({ of }: { of: string | AnyOption }) {
  const machine = useContext(MachineContext);
  // Nothing of a machine that is still to be made is on the server: all of it would be new.
  if (!machine || machine.file.isPlan) return null;
  return <ChangeMark standing={typeof of === "string" ? standingOf(machine.state, of) : standingOf(machine.state, of.setting.option, of.setting as Setting<unknown>)} />;
}

/** Comes into view, and lights up for long enough to be found by the eye. */
function useFound(ids: string[]) {
  const wanted = useContext(Spotlight), isFound = wanted !== undefined && ids.includes(wanted), place = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (isFound) place.current?.scrollIntoView({ block: "center", behavior: "smooth" });
  }, [isFound]);
  return { place, isFound };
}

/** Somebody has just asked for one of these: what hides them opens. */
export function useWanted(options: AnyOption[]): boolean {
  const wanted = useContext(Spotlight), [isWanted, setWanted] = useState(false);
  // It stays open once it has been found.
  useEffect(() => {
    if (wanted !== undefined && options.some(({ setting }) => setting.id === wanted)) setWanted(true);
  }, [wanted]);
  return isWanted;
}

/** One thing to set: what it is on the left, what sets it on the right. */
export function OptionRow({ option, help, children }: { option: AnyOption; help?: string | undefined; children: ReactNode }) {
  const { place, isFound } = useFound([option.setting.id]);
  return (
    <div ref={place} className={`${styles.option} ${isFound ? styles.found : ""}`} title={help}>
      <IconTile icon={option.icon} side={30} />
      <b>
        {option.title}
        <MarkOf of={option} />
      </b>
      <div>{children}</div>
    </div>
  );
}

/** For an editor that is not a row: the search leads to it, and lights it up like one. */
export function FoundArea({ options, children }: { options: AnyOption[]; children: ReactNode }) {
  const { place, isFound } = useFound(options.map(({ setting }) => setting.id));
  return <div ref={place} className={`${styles.area} ${isFound ? styles.found : ""}`}>{children}</div>;
}

/** Rows side by side when there is room for two. */
export const OptionGrid = ({ children }: { children: ReactNode }) => <div className={styles.grid}>{children}</div>;

/** What the server has just refused, until it has been read. */
export const RefusalNotice = ({ children, dismiss, action }: { children: string; dismiss?: () => void; action?: ReactNode }) => (
  <div role="alert" className={styles.notice}>
    <TriangleAlert size={17} aria-hidden />
    <p>{children}</p>
    {action}
    {dismiss && <IconButton icon={X} label="Fermer" isFilled={false} onClick={dismiss} />}
  </div>
);
