import { Archive } from "lucide-react";
import { useEffect, useLayoutEffect, useMemo, useRef, useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { ago, amount, coarse } from "../../design/format.ts";
import { Gauge } from "../../design/Gauge.tsx";
import { Block, Explanation, IconTile } from "../../design/parts.tsx";
import { startOf, strokesIn } from "../../design/strokes.ts";
import { free, share, type Storage, type Usage } from "../../proxmox/cluster.ts";
import { StorageGauge } from "../../storages/StorageCards.tsx";
import { RunningTask } from "../../tasks/TaskLog.tsx";
import { useMachine } from "../context.ts";
import { type Backup, failureOf, valueOf } from "../file.ts";
import { birthOf } from "../words.ts";
import { BackupRow } from "./BackupRow.tsx";
import styles from "./backups.module.css";
import { daysOf } from "./days.ts";
import { NewBackupSheet } from "./NewBackupSheet.tsx";
import { RestoreSheet } from "./RestoreSheet.tsx";

/** What could bring the machine back, and how long ago it was made. */
export function BackupsPage() {
  const { session, known, machine, file, state } = useMachine(), [isBackingUp, setBackingUp] = useState(false), [restored, setRestored] = useState<Backup>();
  const backups = valueOf(state.backups), failure = failureOf(state.backups), storages = session.storagesFor(machine.node, "backup"), running = known.jobs[machine.id], job = running && !running.failure ? running.job : undefined;
  if (failure) return <Explanation>{failure}</Explanation>;
  if (!backups) return null;
  const reload = () => file.load(session.link, machine, storages);
  return (
    <>
      <div className={`${styles.pair} ${storages.length > 3 ? styles.many : ""}`}>
        <Latest backups={backups} backUp={() => setBackingUp(true)} />
        <Rooms storages={storages} />
      </div>
      {backups.length > 0 && (
        <Block title="Sauvegardes" count={`${backups.length}, soit ${amount(backups.reduce((sum, { volume }) => sum + volume.size, 0))}`}>
          <div>
            {backups.map(backup => (
              <BackupRow key={backup.volume.id} session={session} volume={backup.volume} storage={{ node: machine.node, name: backup.storage.name }} machineName={machine.name} isComingBack={job?.is === "restoreBackup" && job.backup === backup.volume.id} reload={reload} restore={() => setRestored(backup)} />
            ))}
          </div>
        </Block>
      )}
      {isBackingUp && <NewBackupSheet close={() => setBackingUp(false)} />}
      {restored && <RestoreSheet backup={restored} close={() => setRestored(undefined)} />}
    </>
  );
}

/** How long the machine has gone without a backup, or the one that is being made. */
function Latest({ backups, backUp }: { backups: Backup[]; backUp: () => void }) {
  const { session, known, machine, file, state, open } = useMachine(), running = known.jobs[machine.id], job = running && !running.failure ? running.job : undefined, storages = session.storagesFor(machine.node, "backup");
  // The one under way, whoever started it: a scheduled one, for example.
  const task = known.tasks.find(({ kind, subject, outcome }) => !outcome && kind === "vzdump" && subject === String(machine.id)), isOurs = job?.is === "backUp", wasRunning = useRef(false);
  useEffect(() => {
    // Nobody waits for the end of one that was started elsewhere.
    if (wasRunning.current && !task && !isOurs) void file.load(session.link, machine, storages);
    wasRunning.current = !!task;
  }, [task?.id]);

  const button = (title: string) => <Button weight="primary" icon={Archive} disabled={!!job || !storages.length} onClick={backUp}>{title}</Button>, latest = backups[0]?.volume.createdAt;
  if (isOurs || task) return (
    <Block title="Sauvegarde en cours" count={isOurs ? `sur ${job.options.storage}` : undefined} actions={<Button weight="quiet" style={{ marginRight: -12 }} onClick={() => open({ is: "machine", id: machine.id, tab: "tasks", ...(task ? { task: task.id } : {}) })}>Voir le journal</Button>}>
      <RunningTask link={session.link} task={task} />
    </Block>
  );
  if (latest !== undefined) return <Block title="Dernière sauvegarde" count={ago(latest)} actions={button("Sauvegarder")}><DaysStrip backups={backups.flatMap(({ volume }) => volume.createdAt ?? [])} /></Block>;
  const setup = valueOf(state.setup), born = setup && birthOf(setup.current);
  // A machine that nothing could bring back.
  return (
    <section style={{ display: "flex", flexDirection: "column", gap: 20, padding: 18, borderRadius: 16, background: "var(--block)" }}>
      <div className={styles.none}>
        <IconTile icon={Archive} tint="var(--accent)" side={46} />
        <h2>{born === undefined ? "Aucune sauvegarde" : `${coarse(Date.now() / 1000 - born)} sans sauvegarde`}</h2>
        {button("Faire la première sauvegarde")}
      </div>
      <DaysStrip backups={[]} pointsAtToday />
    </section>
  );
}

/** A stroke for each of the last days, as many as there is room for. Those with a backup are lit. @param pointsAtToday the stroke of today is where the next one would go */
export function DaysStrip({ backups, pointsAtToday }: { backups: number[]; pointsAtToday?: boolean }) {
  const box = useRef<HTMLDivElement>(null), [width, setWidth] = useState(0);
  useLayoutEffect(() => {
    const watcher = new ResizeObserver(([entry]) => entry && setWidth(entry.contentRect.width));
    watcher.observe(box.current!);
    return () => watcher.disconnect();
  }, []);
  const count = strokesIn(width), { kept, months } = useMemo(() => daysOf(count, backups), [count, backups.join()]);
  return (
    <div ref={box} className={styles.strip} role="img" aria-label={`${kept.size} ${kept.size < 2 ? "jour sauvegardé" : "jours sauvegardés"} sur les ${count} derniers`}>
      <Gauge reading={(day, count) => (kept.has(day) ? "lit" : pointsAtToday && day === count - 1 ? "added" : "bare")} color="var(--good)" height={26} />
      <div>
        {months.map(({ day, title }) => <span key={day} style={{ left: startOf(day) }}>{title}</span>)}
        <span>auj.</span>
      </div>
    </div>
  );
}

/** Where the backups of a machine can go, and how full each place is. */
const Rooms = ({ storages }: { storages: Storage[] }) => (
  <Block title={storages.length > 1 ? "Stockages" : "Stockage"}>
    {!storages.length && <span style={{ color: "var(--warning)" }}>Aucun n’accepte de sauvegardes</span>}
    <div className={styles.rooms}>{storages.map(({ id, name, usage }) => usage && <Room key={id} name={name} room={`${amount(free(usage))} libres`} usage={usage} />)}</div>
  </Block>
);

/** A place that fills up: its name, what is left or taken there, and how full it is. */
export const Room = ({ name, room, usage }: { name: string; room: string; usage: Usage }) => (
  <div className={styles.room}>
    <div>
      <b>{name}</b>
      <span style={share(usage) > 0.9 ? { color: "var(--warning)" } : undefined}>{room}</span>
    </div>
    <StorageGauge usage={usage} />
  </div>
);
