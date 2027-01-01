import { Copy, type LucideIcon } from "lucide-react";
import { type ReactNode, useEffect, useLayoutEffect, useRef, useState } from "react";
import { Button } from "../design/buttons.tsx";
import { IconButton } from "../design/controls.tsx";
import { Gauge } from "../design/Gauge.tsx";
import { Anchored, Popover } from "../design/overlays.tsx";
import overlays from "../design/overlays.module.css";
import { IconTile } from "../design/parts.tsx";
import { useStore } from "../store.ts";
import type { ConsoleCall } from "./call.ts";
import styles from "./consoles.module.css";
import { screenFit } from "./screen.ts";
import { TerminalFinder } from "./tools.tsx";

/** What a button of the console does: something at once, or a question first. @property answers the usual one comes last */
export type Deed = (() => void) | { text: string; consequence?: string; answers: { title: string; perform: () => void }[] };
export type Step = { title: string; icon?: LucideIcon; deed: Deed };
/** What is said where the console would be, and what to press for it to be there. @property command to copy, and to run in the machine @property steps the one that leads to the console comes last @property isWorking it goes away by itself */
export type Notice = { icon: LucideIcon; title: string; detail?: string | undefined; command?: string; steps?: Step[]; isWorking?: boolean };

export function DeedButton({ step: { title, icon, deed }, weight = "secondary", disabled }: { step: Step; weight?: "primary" | "secondary"; disabled?: boolean }) {
  const [isAsking, ask] = useState(false);
  if (typeof deed === "function") return <Button weight={weight} {...(icon ? { icon } : {})} disabled={disabled} onClick={deed}>{title}</Button>;
  const { text, consequence, answers } = deed;
  return (
    <Anchored>
      {(anchor, hook) => (
        <>
          <Button weight={weight} {...(icon ? { icon } : {})} style={hook} disabled={disabled} onClick={() => ask(true)}>{title}</Button>
          {/* As dark as what it comes out of, whatever the theme. Return answers nothing here: it may have been meant for the machine. */}
          <Popover anchor={anchor} isOpen={isAsking} close={() => ask(false)} className={`${overlays.question} ${styles.question}`}>
            <h2>{text}</h2>
            {consequence && <p>{consequence}</p>}
            <footer>
              <Button onClick={() => ask(false)}>Annuler</Button>
              {answers.map(({ title, perform }, index) => <Button key={title} weight={index === answers.length - 1 ? "primary" : "secondary"} onClick={() => { ask(false); perform(); }}>{title}</Button>)}
            </footer>
          </Popover>
        </>
      )}
    </Anchored>
  );
}

/** What a console shows, or why it shows nothing. It takes the keyboard once it is there. */
export function ConsoleScreen({ call, notice, isLive }: { call: ConsoleCall | undefined; notice: Notice | undefined; isLive: boolean }) {
  // What was there is still worth reading, under what is said about it.
  const isAbove = !isLive && !!call?.hasShown;
  return (
    <div className={styles.screen} data-live={isLive}>
      {call && <Face key={call.kind} call={call} isLive={isLive} isHidden={!!notice && !isAbove && !isLive} />}
      {call?.face.is === "terminal" && <TerminalFinder face={call.face} />}
      {notice && <NoticeView notice={notice} isAbove={isAbove || (isLive && !!notice)} />}
    </div>
  );
}

function Face({ call: { face }, isLive, isHidden }: { call: ConsoleCall; isLive: boolean; isHidden: boolean }) {
  const place = useRef<HTMLDivElement>(null), isReal = useStore(screenFit) === "real";
  useLayoutEffect(() => face.show(place.current!), [face]);
  useEffect(() => {
    // Whoever goes through the sections with the arrows holds on to them.
    if (isLive && !document.activeElement?.closest("nav [data-row]:focus-visible")) face.focus();
  }, [face, isLive]);
  return <div ref={place} className={styles.face} data-real={isReal} style={isHidden ? { visibility: "hidden" } : undefined} />;
}

/** The notice, in the middle of a screen that has nothing else to show. */
export const NoticeView = ({ notice: { icon, title, detail, command, steps = [], isWorking }, isAbove = false }: { notice: Notice; isAbove?: boolean }) => (
  <div className={styles.notice} data-above={isAbove}>
    <IconTile icon={icon} side={44} />
    <div>
      <strong>{title}</strong>
      {detail && <p>{detail}</p>}
    </div>
    {command && <div className={styles.command}>{command}<IconButton icon={Copy} label="Copier" isFilled={false} onClick={() => void navigator.clipboard.writeText(command)} /></div>}
    {isWorking && <div className={styles.working}><Gauge reading="working" color="var(--accent)" /></div>}
    {steps.length > 0 && <div className={styles.steps}>{steps.map((step, index) => <DeedButton key={step.title} step={step} weight={index === steps.length - 1 ? "primary" : "secondary"} />)}</div>}
  </div>
);

/** A console in its frame: which one it is and what can be done with it above, the machine itself below. */
export const ConsoleFrame = ({ strip, children }: { strip?: ReactNode; children: ReactNode }) => (
  <section className={styles.frame}>
    {strip && <div className={styles.strip}>{strip}</div>}
    {children}
  </section>
);
