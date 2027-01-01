import { Camera, Play, Undo2 } from "lucide-react";
import { useState } from "react";
import { AnswerRow, Switch } from "../../design/controls.tsx";
import { coarse, precise } from "../../design/format.ts";
import { Sheet } from "../../design/overlays.tsx";
import { loadOf } from "../../proxmox/cluster.ts";
import type { Snapshot } from "../../proxmox/snapshots.ts";
import { BeforeAfter } from "../BeforeAfter.tsx";
import { useMachine } from "../context.ts";
import type { Job } from "../jobs.ts";

/** Puts a machine back as it was in a snapshot, once it is clear what goes away. @param lastKept the last one on the way to the present: what has changed since then is nowhere else */
export function GoBackSheet({ target, lastKept, close }: { target: Snapshot; lastKept: Snapshot | undefined; close: () => void }) {
  const { session, machine } = useMachine(), [startsAfter, setStartsAfter] = useState(loadOf(machine) !== undefined), job: Job = { is: "restoreSnapshot", name: target.name };
  const loss = lastKept?.takenAt ? `${coarse(Math.max(0, Date.now() / 1000 - lastKept.takenAt))} de changements perdus` : "Tout ce qu’elle contient est perdu";
  return (
    <Sheet icon={Undo2} title={`Revenir à ${target.name}`} confirmation="Revenir à cet état" isDangerous close={close} confirm={() => void (startsAfter && !target.hasMemory ? session.launchThenStart(job, machine) : session.launch(job, machine))}>
      <BeforeAfter
        losses={[loss]} remainder={lastKept && lastKept.name !== target.name ? `Le reste est dans ${lastKept.name}` : undefined}
        after={{ icon: Camera, title: target.name, facts: [...(target.takenAt ? [precise(target.takenAt)] : []), ...(target.hasMemory ? ["Disques, réglages et mémoire", "Reprend là où elle en était"] : ["Disques et réglages"])] }}
      />
      {/* With its memory, it goes on by itself. */}
      {!target.hasMemory && <AnswerRow icon={Play} title="Démarrer ensuite"><Switch label="Démarrer ensuite" isOn={startsAfter} set={setStartsAfter} /></AnswerRow>}
    </Sheet>
  );
}
