import { Check, Copy } from "lucide-react";
import { type ReactNode, useLayoutEffect, useRef, useState } from "react";
import { Button } from "../design/buttons.tsx";
import { IconButton } from "../design/controls.tsx";
import { precise } from "../design/format.ts";
import { Gauge } from "../design/Gauge.tsx";
import { Anchored, type Question, QuestionPopover } from "../design/overlays.tsx";
import { Block, Explanation, StateText } from "../design/parts.tsx";
import { failureOf, valueOf } from "../machines/file.ts";
import { interrupt } from "../proxmox/calls.ts";
import type { Task } from "../proxmox/tasks.ts";
import { attempt, type Link } from "../servers/link.ts";
import { explain } from "../servers/refusal.ts";
import { failureOfTask, taskWords } from "../words/tasks.ts";
import { useLog } from "./log.ts";
import { lasted, progressIn, readLine } from "./task.ts";
import styles from "./tasks.module.css";

/** What a task was, and all it wrote, as it writes it. @param action the way to the machine it is about, where it is not obvious */
export function TaskLog({ link, task, action }: { link: Link; task: Task; action?: ReactNode }) {
  const isRunning = !task.outcome, log = useLog(link, task.id, isRunning), lines = valueOf(log), refusal = failureOf(log), failure = failureIn(task, lines ?? []), [trouble, setTrouble] = useState<string>();
  const state = isRunning ? { text: "En cours", tint: "var(--accent)" } : failure ? { text: "Échec", tint: "var(--danger)" }
    // `TASK WARNINGS: 2`
    : readLine(lines?.at(-1) ?? "").tone === "warning" ? { text: "Avertissements", tint: "var(--warning)" } : { text: "Réussie", tint: "var(--good)" };
  const stop = async () => {
    const answer = await attempt(() => interrupt(link, task.id));
    setTrouble("refusal" in answer ? explain(answer.refusal) : undefined);
  };
  return (
    <Block
      title={taskWords(task.kind).title}
      actions={
        <div className={styles.actions}>
          {action}
          {isRunning && <Interrupt stop={() => void stop()} />}
          {lines?.length ? <CopyLog lines={lines} /> : null}
        </div>
      }
    >
      <div className={styles.facts}>
        <StateText {...state} />
        <span>{precise(task.startedAt)}</span>
        {lasted(task) && <span>{lasted(task)}</span>}
        <span>{task.user}</span>
      </div>
      {failure && <Explanation>{failure}</Explanation>}
      {trouble && <Explanation>{trouble}</Explanation>}
      {isRunning && <Gauge reading={progressIn(lines ?? []) ?? "working"} color="var(--accent)" />}
      {refusal ? <Explanation>{refusal}</Explanation> : <LogText lines={lines} />}
    </Block>
  );
}

/** Why it failed. A backup only says `job errors`: its log knows which. */
function failureIn(task: Task, log: string[]): string | undefined {
  const told = failureOfTask(task);
  return told === "job errors" ? (log.map(line => line.match(/Backup of VM \d+ failed - (.+)/)?.[1]).findLast(Boolean) ?? told) : told;
}

const Interrupt = ({ stop }: { stop: () => void }) => {
  const [question, setQuestion] = useState<Question>();
  return (
    <Anchored>
      {(anchor, hook) => (
        <>
          <Button style={hook} onClick={() => setQuestion({ text: "Interrompre cette tâche\u00A0?", consequence: "Ce qu’elle a déjà fait reste en l’état.", confirmation: "Interrompre", perform: stop })}>Interrompre</Button>
          <QuestionPopover anchor={anchor} question={question} close={() => setQuestion(undefined)} />
        </>
      )}
    </Anchored>
  );
};

function CopyLog({ lines }: { lines: string[] }) {
  const [isCopied, setCopied] = useState(false);
  return <IconButton icon={isCopied ? Check : Copy} label="Copier le journal" onClick={() => void navigator.clipboard.writeText(lines.join("\n")).then(() => { setCopied(true); setTimeout(() => setCopied(false), 1400); })} />;
}

/** The end is what matters: it shows first, and stays in view while more comes, unless somebody has gone up to read. */
export function LogText({ lines }: { lines: string[] | undefined }) {
  const box = useRef<HTMLDivElement>(null), isFollowing = useRef(true);
  useLayoutEffect(() => {
    if (isFollowing.current && box.current) box.current.scrollTop = box.current.scrollHeight;
  }, [lines?.length]);
  return (
    <div ref={box} className={styles.log} tabIndex={0} role="log" onScroll={({ currentTarget: { scrollTop, clientHeight, scrollHeight } }) => { isFollowing.current = scrollTop + clientHeight > scrollHeight - 24; }}>
      {lines?.length === 0 && <div style={{ color: "var(--secondary)" }}>Rien d’écrit</div>}
      {lines?.map((line, index) => {
        const { prefix, text, tone } = readLine(line);
        return <div key={index} className={tone === "plain" ? undefined : styles[tone]}>{prefix && <i>{prefix}</i>}{text}</div>;
      })}
    </div>
  );
}

/** How far a task is, and the last thing it wrote. */
export function RunningTask({ link, task }: { link: Link; task: Task | undefined }) {
  const lines = valueOf(useLog(link, task?.id, true)) ?? [];
  return (
    <div className={styles.progress}>
      <Gauge reading={progressIn(lines) ?? "working"} color="var(--accent)" height={22} />
      <span>{readLine(lines.at(-1) ?? "").text.trim() || "\u00A0"}</span>
    </div>
  );
}
