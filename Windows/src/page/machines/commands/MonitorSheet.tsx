import { Activity } from "lucide-react";
import { type KeyboardEvent, useLayoutEffect, useRef, useState } from "react";
import * as v from "valibot";
import { Button } from "../../design/buttons.tsx";
import { TextField } from "../../design/controls.tsx";
import { Anchored, type Question, QuestionPopover, Sheet } from "../../design/overlays.tsx";
import { pathOf } from "../../proxmox/calls.ts";
import { withDe } from "../../words/french.ts";
import { type Command, commandWords, courseOf } from "../commands.ts";
import { useMachine } from "../context.ts";
import { failureOf, type Reading, reading, valueOf } from "../file.ts";
import styles from "./commands.module.css";

/** A few that read without touching anything, to start with. */
const usual = ["info status", "info block", "info network", "info cpus", "help"];
/** What a command amounts to, for those that stop the machine in the middle of what it does. `quit` looks like the way out of the monitor. */
const cuts: Record<string, Command> = { quit: "stop", q: "stop", system_reset: "reset" };

/** Talks to QEMU, which runs the machine, for whoever knows its commands. */
export function MonitorSheet({ close }: { close: () => void }) {
  const { session, machine } = useMachine(), [exchanges, setExchanges] = useState<{ id: number; command: string; answer: Reading<string> }[]>([]), [typed, setTyped] = useState(""), [question, setQuestion] = useState<Question>();
  /** How far back the arrows have gone. */
  const [recalled, setRecalled] = useState<number>(), box = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => void box.current?.scrollTo(0, box.current.scrollHeight), [exchanges]);

  const send = async (command: string) => {
    const id = (exchanges.at(-1)?.id ?? 0) + 1;
    setTyped("");
    setRecalled(undefined);
    // Enough to read again what was just done.
    setExchanges(before => [...before, { id, command, answer: undefined }].slice(-100));
    const answer = await reading(async () => (v.parse(v.nullish(v.string(), ""), await session.link.send("POST", [...pathOf(machine), "monitor"], { command })) ?? "").replaceAll("\r\n", "\n").replace(/^\n+|\n+$/g, ""));
    setExchanges(before => before.map(exchange => (exchange.id === id ? { ...exchange, answer } : exchange)));
    // It may have paused the machine, or turned it off.
    await session.refresh();
  };
  const submit = () => {
    const command = typed.trim(), cut = cuts[command.split(/\s+/)[0] ?? ""], course = cut && courseOf(cut, machine);
    if (!command) return;
    // In the words of the command of the app that does the same.
    if (course && "job" in course && course.question) setQuestion({ ...course.question, confirmation: commandWords[cut].title, perform: () => void send(command) });
    else void send(command);
  };
  const recall = (event: KeyboardEvent) => {
    if (event.key === "Enter") {
      event.preventDefault();
      return submit();
    }
    const step = { ArrowUp: -1, ArrowDown: 1 }[event.key], at = (recalled ?? exchanges.length) + (step ?? 0);
    // Nothing comes after what is being typed.
    if (!step || at < 0 || (recalled === undefined && step > 0)) return;
    event.preventDefault();
    setRecalled(at < exchanges.length ? at : undefined);
    setTyped(exchanges[at]?.command ?? "");
  };
  return (
    <Sheet icon={Activity} title={`Moniteur ${withDe(machine.name)}`} width={680} close={close}>
      <div ref={box} className={styles.answers}>
        {exchanges.map(({ id, command, answer }) => (
          <div key={id}>
            <pre>{command}</pre>
            {failureOf(answer) ? <pre style={{ color: "var(--danger)" }}>{failureOf(answer)}</pre> : <pre>{answer ? valueOf(answer) : "…"}</pre>}
          </div>
        ))}
        {!exchanges.length && <div className={styles.usual}>{usual.map(command => <Button key={command} onClick={() => void send(command)}>{command}</Button>)}</div>}
      </div>
      <Anchored>
        {(anchor, hook) => (
          <div className={styles.typing} style={hook}>
            <TextField isCode label="Commande" placeholder="Commande" value={typed} set={setTyped} onKeyDown={recall} autoFocus />
            <Button weight="primary" disabled={!typed.trim()} onClick={submit}>Envoyer</Button>
            <QuestionPopover anchor={anchor} question={question} close={() => setQuestion(undefined)} />
          </div>
        )}
      </Anchored>
    </Sheet>
  );
}
