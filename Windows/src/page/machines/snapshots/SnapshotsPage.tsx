import { Camera, MemoryStick, Pencil, Trash2 } from "lucide-react";
import { useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { ago, precise } from "../../design/format.ts";
import { Anchored, MoreMenu, type Question, QuestionPopover } from "../../design/overlays.tsx";
import { Explanation, IconTile } from "../../design/parts.tsx";
import { pathOf } from "../../proxmox/calls.ts";
import type { Snapshot } from "../../proxmox/snapshots.ts";
import { machineIcon, standing } from "../../words/machines.ts";
import { useMachine } from "../context.ts";
import { EditableNotes } from "../EditableNotes.tsx";
import { failureOf, valueOf } from "../file.ts";
import { birthOf } from "../words.ts";
import { GoBackSheet } from "./GoBackSheet.tsx";
import { LineageRow } from "./LineageRow.tsx";
import { type Lineage, lineageOf, type Step } from "./lineage.ts";
import { NewSnapshotSheet } from "./NewSnapshotSheet.tsx";
import styles from "./snapshots.module.css";

/** The life of a machine as a line that goes down from the present, and the moments it can go back to. */
export function SnapshotsPage() {
  const { known, cluster, machine, state } = useMachine(), [isTaking, setTaking] = useState(false), [target, setTarget] = useState<Snapshot>();
  const snapshots = valueOf(state.snapshots), failure = failureOf(state.snapshots), setup = valueOf(state.setup), origin = setup?.current.options.parent, job = known.jobs[machine.id], isWorking = !!job && !job.failure;
  if (failure) return <Explanation>{failure}</Explanation>;
  if (!snapshots) return null;

  // With the one that is being taken, in its place.
  const coming = isWorking && job.job.is === "takeSnapshot" && !snapshots.some(({ name }) => job.job.is === "takeSnapshot" && name === job.job.name) ? job.job : undefined;
  const lineage: Lineage = coming ? lineageOf([...snapshots, { name: coming.name, notes: coming.notes, hasMemory: coming.keepsMemory, parent: origin, takenAt: undefined }], coming.name) : lineageOf(snapshots, origin);
  const isFirst = !lineage.steps.length, isTemplate = machine.state.is === "template", canTake = !isWorking && !isTemplate, take = () => setTaking(true), born = setup && birthOf(setup.current), start = { lane: 0, isPast: false };
  return (
    <div>
      <LineageRow laneCount={lineage.laneCount} leaving={isFirst ? start : lineage.present} tile={<IconTile icon={machineIcon(machine)} tint={standing(machine, cluster).tint} />}>
        <div className={`${styles.content} ${styles.centred}`}>
          <div><b>Maintenant</b></div>
          {!isFirst && <Button weight="primary" icon={Camera} disabled={!canTake} title={isTemplate ? "Un modèle ne change pas\u00A0: il n’a pas d’instantané" : undefined} onClick={take}>Prendre un instantané</Button>}
        </div>
      </LineageRow>
      {isFirst && (
        <LineageRow laneCount={1} arriving={[start]} leaving={born === undefined ? undefined : start} tile={<IconTile icon={Camera} tint="var(--accent)" />}>
          <div className={`${styles.content} ${styles.centred}`}><div><span><Button weight="primary" disabled={!canTake} onClick={take}>Prendre le premier instantané</Button></span></div></div>
        </LineageRow>
      )}
      {isFirst && born !== undefined && (
        <LineageRow laneCount={1} arriving={[start]} reach={9} tile={<i className={styles.birth} />}>
          <div className={`${styles.content} ${styles.centred}`}><div><span>Création</span><div className={styles.facts}>{precise(born)}</div></div></div>
        </LineageRow>
      )}
      {lineage.steps.map(step => <Row key={step.snapshot.name} step={step} laneCount={lineage.laneCount} goBack={() => setTarget(step.snapshot)} />)}
      {isTaking && <NewSnapshotSheet close={() => setTaking(false)} />}
      {target && <GoBackSheet target={target} lastKept={snapshots.find(({ name }) => name === origin)} close={() => setTarget(undefined)} />}
    </div>
  );
}

/** A snapshot on the line, and what can be done with it. */
function Row({ step: { snapshot, lane, arriving, leaving, passing }, laneCount, goBack }: { step: Step; laneCount: number; goBack: () => void }) {
  const { session, known, machine, file } = useMachine(), { name, notes, takenAt, hasMemory } = snapshot, [isEditing, setEditing] = useState(false), [question, setQuestion] = useState<Question>();
  const running = known.jobs[machine.id], job = running && !running.failure ? running.job : undefined;
  const activity = job && "name" in job && job.name === name ? { takeSnapshot: "En cours", restoreSnapshot: "Retour en cours", deleteSnapshot: "Suppression en cours" }[job.is] : undefined;
  const save = async (text: string) => {
    await session.link.send("PUT", [...pathOf(machine), "snapshot", name, "config"], { description: text });
    await file.load(session.link, machine, session.storagesFor(machine.node, "backup"));
  };
  const remove = () => setQuestion({
    text: `Supprimer ${name}\u00A0?`, consequence: takenAt ? `Il ne sera plus possible de revenir au ${precise(takenAt)}. La machine ne change pas.` : undefined, confirmation: "Supprimer",
    perform: () => void session.launch({ is: "deleteSnapshot", name }, machine),
  });
  return (
    <LineageRow lane={lane} laneCount={laneCount} arriving={arriving} leaving={leaving} passing={passing} tile={<IconTile icon={Camera} tint={activity && "var(--accent)"} />}>
      <div className={styles.content}>
        <div>
          <b>{name}</b>
          <div className={styles.facts}>
            {activity ? <span style={{ color: "var(--accent)" }}>{activity}</span> : takenAt && <><span>{precise(takenAt)}</span><span>{ago(takenAt)}</span></>}
            {hasMemory && <span><MemoryStick size={13} strokeWidth={1.9} color="var(--memory)" aria-hidden />Avec la mémoire</span>}
          </div>
          <EditableNotes notes={notes} isEditing={isEditing} close={() => setEditing(false)} read={async () => notes} save={save} />
        </div>
        <Anchored>
          {(anchor, hook) => (
            <div className={styles.actions} style={hook}>
              <Button disabled={!!job} title="Remet les disques et les réglages comme ils étaient (rollback)" onClick={goBack}>Revenir ici</Button>
              <MoreMenu label="Autres actions" families={[[{ title: notes ? "Modifier les notes" : "Ajouter des notes", icon: Pencil, isOff: !!job, choose: () => setEditing(true) }], [{ title: "Supprimer", icon: Trash2, isDangerous: true, isOff: !!job, choose: remove }]]} />
              <QuestionPopover anchor={anchor} question={question} close={() => setQuestion(undefined)} />
            </div>
          )}
        </Anchored>
      </div>
    </LineageRow>
  );
}
