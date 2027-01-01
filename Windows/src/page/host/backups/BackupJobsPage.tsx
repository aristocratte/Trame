import { CalendarClock, CopyPlus, MoonStar, Plus, SlidersHorizontal, Trash2 } from "lucide-react";
import { useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { IconButton, Switch } from "../../design/controls.tsx";
import { amount, precise } from "../../design/format.ts";
import { Anchored, MoreMenu, type Question, QuestionPopover } from "../../design/overlays.tsx";
import { Block, Empty, Explanation, ListRow } from "../../design/parts.tsx";
import { RefusalNotice } from "../../machines/marks.tsx";
import { addJob, type BackupJob, changeJob, newJobID, readingJobs, removeJob, runJob, takes } from "../../proxmox/backupJobs.ts";
import { volumesOn } from "../../proxmox/calls.ts";
import type { Machine } from "../../proxmox/cluster.ts";
import { type Pool, readingPools } from "../../proxmox/pools.ts";
import type { Volume } from "../../proxmox/volumes.ts";
import { attempt } from "../../servers/link.ts";
import { machineIcon } from "../../words/machines.ts";
import { useDesk, useHost } from "../host.ts";
import { HostFrame } from "../HostFrame.tsx";
import { JobSheet, usualJob } from "./JobSheet.tsx";
import { dayAndTime, retentionWords, subjectsOf, whenWords } from "./words.ts";

/** @property latest the last backup of each machine, wherever it is */
type Content = { jobs: BackupJob[]; pools: Pool[]; latest: Map<number, Volume> };

/** The backups that are made without being asked for: which machines have some, and the jobs that make them. */
export function BackupJobsPage() {
  const { session, known, cluster } = useHost(), { link } = session, storages = cluster.storages.filter(({ accepts, usage }) => accepts.includes("backup") && usage), machines = cluster.machines.filter(({ state }) => state.is !== "template"), [sheet, open] = useState<{ job: BackupJob; isNew: boolean }>();
  const read = async (): Promise<Content> => {
    const [jobs, pools, ...volumes] = await Promise.all([readingJobs(link), attempt(() => readingPools(link)), ...storages.map(({ node, name }) => attempt(() => volumesOn(link, { node, name }, { content: "backup" })))]), latest = new Map<number, Volume>();
    // A storage that does not answer hides nothing of the others.
    for (const volume of volumes.flatMap(answer => ("value" in answer ? answer.value : []))) if (volume.machine !== undefined && (volume.createdAt ?? 0) > (latest.get(volume.machine)?.createdAt ?? 0)) latest.set(volume.machine, volume);
    return { jobs, pools: "value" in pools ? pools.value : [], latest };
  };
  // Again once a backup has ended.
  const desk = useDesk(read, [link, Object.values(known.endedJobs).join()]), { value } = desk, plan = () => value && open({ job: usualJob(machines, storages, value.latest), isNew: true });
  // On every host that has something for it.
  const run = (job: BackupJob) => void desk.ask(async () => { for (const node of job.node ? [job.node] : cluster.nodes.filter(({ load }) => load).map(({ id }) => id)) await runJob(link, job, node); }).then(() => session.refresh());
  return (
    <HostFrame section="backups" isAboutOne={false} commands={!!value?.jobs.length && <Button weight="primary" icon={Plus} onClick={plan}>Planifier</Button>}>
      {desk.refusal && <RefusalNotice dismiss={() => desk.setRefusal(undefined)}>{desk.refusal}</RefusalNotice>}
      {desk.failure && <Explanation>{desk.failure}</Explanation>}
      {value && (
        <>
          <Block title="Planifiées" count={value.jobs.length || undefined}>
            {value.jobs.length ? <div>{value.jobs.map(job => <JobRow key={job.id} job={job} machines={cluster.machines} run={() => run(job)} edit={() => open({ job, isNew: false })} turn={isOn => void desk.ask(() => changeJob(link, job, { ...job, isOn }))} copy={() => void desk.ask(() => addJob(link, { ...job, id: newJobID() }))} remove={() => void desk.ask(() => removeJob(link, job.id))} />)}</div> : (
              <Empty icon={MoonStar} text={storages.length ? "Rien n’est sauvegardé tout seul" : "Aucun stockage n’accepte de sauvegardes"}><Button weight="primary" disabled={!storages.length} onClick={plan}>Tout sauvegarder chaque nuit</Button></Empty>
            )}
          </Block>
          <Coverage {...value} machines={machines} />
          {sheet && <JobSheet {...value} {...sheet} machines={machines} storages={[...new Map(storages.map(storage => [storage.name, storage])).values()]} close={() => open(undefined)} confirm={job => void desk.ask(() => (sheet.isNew ? addJob(link, job) : changeJob(link, sheet.job, job)))} />}
        </>
      )}
    </HostFrame>
  );
}

function JobRow({ job, machines, run, edit, turn, copy, remove }: { job: BackupJob; machines: Machine[]; run: () => void; edit: () => void; turn: (isOn: boolean) => void; copy: () => void; remove: () => void }) {
  const { isOn, nextRun, retention, destination, comment } = job, [question, ask] = useState<Question>();
  return (
    <ListRow icon={CalendarClock} {...(isOn ? { tint: "var(--good)" } : {})} title={whenWords(job.schedule)} detail={[subjectsOf(job, machines), `sur ${destination.name}`, retention && retentionWords(retention), isOn && nextRun && `prochaine ${dayAndTime(nextRun)}`, comment].filter(Boolean).join("\u2003")}>
      <Button title="Maintenant, sans attendre son heure" onClick={run}>Lancer</Button>
      <IconButton icon={SlidersHorizontal} label="Modifier" onClick={edit} />
      <span style={{ margin: "0 6px" }}><Switch label="Active" isOn={isOn} set={turn} /></span>
      <Anchored>
        {(anchor, hook) => (
          <span style={hook}>
            <MoreMenu label="Autres actions" families={[[{ title: "Dupliquer", icon: CopyPlus, choose: copy }], [{ title: "Supprimer…", icon: Trash2, isDangerous: true, choose: () => ask({ text: "Ne plus faire ces sauvegardes\u00A0?", consequence: "Celles qui sont déjà faites restent.", confirmation: "Supprimer", perform: remove }) }]]} />
            <QuestionPopover anchor={anchor} question={question} close={() => ask(undefined)} />
          </span>
        )}
      </Anchored>
    </ListRow>
  );
}

/** Each machine, and whether somebody could get it back. */
const Coverage = ({ jobs, pools, latest, machines }: Content & { machines: Machine[] }) => (
  <Block title="Machines" count={machines.length}>
    <div>
      {machines.map(machine => {
        const runs = jobs.filter(job => job.isOn && takes(job, machine, pools)).flatMap(({ nextRun }) => nextRun ?? []), next = runs.length ? Math.min(...runs) : undefined, last = latest.get(machine.id);
        return <ListRow key={machine.id} icon={machineIcon(machine)} tint={next ? "var(--good)" : "var(--warning)"} title={machine.name} detail={last ? `Dernière le ${precise(last.createdAt ?? 0)}, ${amount(last.size)}` : "Jamais sauvegardée"}><span style={{ color: "var(--secondary)" }}>{next ? `Prochaine ${dayAndTime(next)}` : "Rien de planifié"}</span></ListRow>;
      })}
    </div>
  </Block>
);
