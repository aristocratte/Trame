import { ClockArrowUp } from "lucide-react";
import { useEffect, useState } from "react";
import { Button } from "../design/buttons.tsx";
import { Anchored, FloatingBar, type Question, QuestionPopover } from "../design/overlays.tsx";
import { loadOf } from "../proxmox/cluster.ts";
import { counted } from "../words/french.ts";
import { useMachine } from "./context.ts";
import { waitingOptions } from "./file.ts";

/** What has been changed and not sent, or what waits for a restart. It floats above the page until that is settled. */
export function ChangesBar() {
  const { session, known, machine, file, state } = useMachine(), changed = Object.keys(state.edits).length, waiting = waitingOptions(state).length, [question, setQuestion] = useState<Question>();
  const apply = () => void file.apply(session.link, machine, session.storagesFor(machine.node, "backup"));
  useEffect(() => {
    const press = (event: KeyboardEvent) => {
      if (!changed || !(event.ctrlKey || event.metaKey) || event.key.toLowerCase() !== "s") return;
      event.preventDefault();
      apply();
    };
    window.addEventListener("keydown", press);
    return () => window.removeEventListener("keydown", press);
  });
  if (changed) return (
    <FloatingBar>
      <i />
      <span>{counted(changed, "modification")}</span>
      {state.refusal && <p>{state.refusal}</p>}
      <Button weight="quiet" disabled={state.isApplying} onClick={() => file.discard()}>Annuler</Button>
      <Button weight="primary" disabled={state.isApplying} title="Ctrl S" onClick={apply}>Appliquer</Button>
    </FloatingBar>
  );
  if (!waiting || !loadOf(machine)) return null;
  return (
    <Anchored>
      {(anchor, hook) => (
        <FloatingBar>
          <ClockArrowUp size={15} strokeWidth={2} color="var(--warning)" aria-hidden />
          <span>{waiting === 1 ? "1 réglage attend un redémarrage" : `${waiting} réglages attendent un redémarrage`}</span>
          <Button style={hook} disabled={!!known.jobs[machine.id] && !known.jobs[machine.id]?.failure} onClick={() => setQuestion({ text: `Redémarrer ${machine.name}\u00A0?`, confirmation: "Redémarrer", perform: () => void session.launch({ is: "power", action: "reboot" }, machine) })}>Redémarrer</Button>
          <QuestionPopover anchor={anchor} question={question} close={() => setQuestion(undefined)} />
        </FloatingBar>
      )}
    </Anchored>
  );
}
