import { Bell, CalendarClock, Gauge, HardDrive, History, Lock, Minimize2, Server } from "lucide-react";
import { useEffect, useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { Advanced, AnswerRow, NumberField, Paragraph, Picker, Switch, TextField, Titled, Toggles } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { compressions, ModeChoice } from "../../machines/backups/NewBackupSheet.tsx";
import { type BackupJob, datesOf, newJobID, notices, type Selection, takes } from "../../proxmox/backupJobs.ts";
import { type Machine, roomiest, type Storage } from "../../proxmox/cluster.ts";
import type { Pool } from "../../proxmox/pools.ts";
import { attempt } from "../../servers/link.ts";
import { RetentionField } from "../../storages/RetentionField.tsx";
import { StorageCards } from "../../storages/StorageCards.tsx";
import { useHost } from "../host.ts";
import { RhythmField } from "./RhythmField.tsx";
import { outlookOf, proposalFor, weightOf } from "./words.ts";

/** Filled in for every machine, every night. */
export function usualJob(machines: Machine[], storages: Storage[], latest: Map<number, { size: number }>): BackupJob {
  const storage = roomiest(storages);
  return {
    id: newJobID(), isOn: true, comment: "", machines: { is: "all", except: [] }, node: undefined, destination: { is: "storage", name: storage?.name ?? "" }, schedule: "02:30", catchesUp: true, nextRun: undefined, retention: proposalFor(weightOf(machines, latest, storage)),
    mode: "snapshot", compression: "zstd", notes: "{{guestname}}", isProtected: false, skippedPaths: [], notice: "auto", recipients: "", script: "", effort: { bandwidth: null, diskPriority: null }, others: {},
  };
}
const noticeWords: Record<(typeof notices)[number], string> = { auto: "Selon les destinataires", "notification-system": "Notifications du serveur", "legacy-sendmail": "Par mail", none: "Personne" };

type Props = { job: BackupJob; isNew: boolean; machines: Machine[]; storages: Storage[]; pools: Pool[]; latest: Map<number, { size: number }>; close: () => void; confirm: (job: BackupJob) => void };
/** Everything about one scheduled backup. */
export function JobSheet({ job: first, isNew, machines, storages, pools, latest, close, confirm }: Props) {
  const { session: { link }, cluster: { nodes } } = useHost(), [job, setJob] = useState(first), { schedule, destination, effort } = job, edit = (news: Partial<BackupJob>) => setJob(job => ({ ...job, ...news })), /** The server knows best when a schedule comes round. */ [answer, setAnswer] = useState<{ dates: number[]; flaw?: string }>({ dates: [] });
  useEffect(() => {
    let isOver = false;
    const timer = setTimeout(() => void attempt(() => datesOf(link, schedule, 3)).then(answer => isOver || setAnswer("value" in answer ? { dates: answer.value } : { dates: [], flaw: "Proxmox ne comprend pas cet horaire" })), 250);
    return () => { isOver = true; clearTimeout(timer); };
  }, [schedule]);
  // Of the machines it takes, where it puts them.
  const weight = weightOf(machines.filter(machine => takes(job, machine, pools)), latest, storages.find(({ name }) => name === destination.name)), isReady = !answer.flaw && !!destination.name && !(job.machines.is === "only" && !job.machines.machines.length);
  const text = (title: string, value: string, set: (text: string) => void, placeholder = "") => <Titled title={title}><TextField label={title} value={value} set={set} placeholder={placeholder} /></Titled>;
  return (
    <Sheet icon={CalendarClock} title={isNew ? "Planifier une sauvegarde" : "Sauvegarde planifiée"} confirmation={isNew ? "Planifier" : "Enregistrer"} isReady={isReady} width={660} close={close} confirm={() => confirm(job)}>
      <Titled title="Quand"><RhythmField schedule={schedule} set={schedule => edit({ schedule })} dates={answer.dates} flaw={answer.flaw} /></Titled>
      <Titled title="Machines"><MachinesField chosen={job.machines} set={machines => edit({ machines })} machines={machines} pools={pools} /></Titled>
      <Titled title="Où">{destination.is === "folder" ? <span>{destination.name}</span> : <StorageCards storages={storages} added={weight.each} value={destination.name} set={name => edit({ destination: { is: "storage", name } })} />}</Titled>
      <Titled title="Garder, pour chaque machine"><RetentionField retention={job.retention} set={retention => edit({ retention })} outlook={outlookOf(job.retention ?? {}, schedule, weight)} /></Titled>
      <ModeChoice kind="virtualMachine" value={job.mode} set={mode => edit({ mode })} />
      <Advanced>
        <div>
          <AnswerRow icon={History} title="Rattraper une sauvegarde manquée" help="repeat-missed&nbsp;: si le serveur était éteint à l’heure dite, elle part dès son retour."><Switch label="Rattraper une sauvegarde manquée" isOn={job.catchesUp} set={catchesUp => edit({ catchesUp })} /></AnswerRow>
          <AnswerRow icon={Lock} title="Empêcher la suppression" help="protected&nbsp;: Proxmox ne supprime alors jamais ces sauvegardes, même au-delà du nombre à garder."><Switch label="Empêcher la suppression" isOn={job.isProtected} set={isProtected => edit({ isProtected })} /></AnswerRow>
          <AnswerRow icon={Minimize2} title="Compression"><Segments label="Compression" choices={[...compressions]} value={job.compression} choose={compression => edit({ compression })} /></AnswerRow>
          <AnswerRow icon={Bell} title="Prévenir"><Picker label="Prévenir" value={job.notice} set={notice => edit({ notice })} choices={notices.map(value => ({ value, title: noticeWords[value] }))} width={230} /></AnswerRow>
          {nodes.length > 1 && <AnswerRow icon={Server} title="Serveur"><Picker label="Serveur" value={job.node ?? ""} set={node => edit({ node: node || undefined })} choices={[{ value: "", title: "Tous" }, ...nodes.map(({ id }) => ({ value: id, title: id }))]} width={230} /></AnswerRow>}
          <AnswerRow icon={Gauge} title="Débit maximal"><NumberField label="Débit maximal" value={effort.bandwidth === null ? null : effort.bandwidth / 1024} set={rate => edit({ effort: { ...effort, bandwidth: rate === null ? null : Math.round(rate * 1024) } })} isWhole={false} unit="Mo/s" placeholder="Illimité" width={130} /></AnswerRow>
          <AnswerRow icon={HardDrive} title="Priorité du disque" help="ionice&nbsp;: 0 passe avant tout le reste, 7 laisse passer les autres, 8 n’avance que quand le disque ne fait rien."><NumberField label="Priorité du disque" value={effort.diskPriority} set={diskPriority => edit({ effort: { ...effort, diskPriority } })} max={8} placeholder="7" width={130} /></AnswerRow>
        </div>
        {text("Destinataires des mails", job.recipients, recipients => edit({ recipients }), "moi@exemple.fr")}
        <Titled title="Dossiers laissés de côté dans les conteneurs"><Paragraph label="Dossiers laissés de côté" rows={2} value={job.skippedPaths.join("\n")} set={text => edit({ skippedPaths: text ? text.split("\n") : [] })} placeholder="/var/cache/*" /></Titled>
        <Titled title="Notes"><span title="{{guestname}}, {{vmid}}, {{node}} et {{cluster}} sont remplacés dans chaque sauvegarde."><Paragraph label="Notes" rows={1} value={job.notes} set={notes => edit({ notes })} /></span></Titled>
        {text("Commentaire", job.comment, comment => edit({ comment }))}
        {text("Script du serveur, à chaque étape", job.script, script => edit({ script }), "/usr/local/bin/hook.pl")}
      </Advanced>
    </Sheet>
  );
}

/** Which machines it takes: all of them and those to come, some, or whatever is in a pool. */
function MachinesField({ chosen, set, machines, pools }: { chosen: Selection; set: (chosen: Selection) => void; machines: Machine[]; pools: Pool[] }) {
  const all = machines.map(({ id }) => id), taken = chosen.is === "all" ? all.filter(id => !chosen.except.includes(id)) : chosen.is === "only" ? chosen.machines : [], without = (those: number[]) => all.filter(id => !those.includes(id));
  const go = (way: Selection["is"]) => set(way === "pool" ? { is: "pool", name: pools[0]?.id ?? "" } : way === "only" ? { is: "only", machines: taken } : { is: "all", except: taken.length ? without(taken) : [] });
  return (
    <>
      <div style={{ display: "flex" }}><Segments label="Lesquelles" choices={[{ value: "all", title: "Toutes, même les prochaines" }, { value: "only", title: "Celles-ci" }, ...(pools.length ? [{ value: "pool" as const, title: "Un pool" }] : [])]} value={chosen.is} choose={go} /></div>
      {chosen.is === "pool" ? <Picker label="Pool" value={chosen.name} set={name => set({ is: "pool", name })} choices={pools.map(({ id }) => ({ value: id, title: id }))} width={240} /> : (
        <Toggles label="Machines" choices={machines.map(({ id, name }) => ({ value: String(id), title: name }))} values={taken.map(String)} set={ids => { const those = ids.map(Number).sort((a, b) => a - b); set(chosen.is === "all" ? { is: "all", except: without(those) } : { is: "only", machines: those }); }} />
      )}
    </>
  );
}
