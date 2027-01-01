import { Archive, X } from "lucide-react";
import { useState } from "react";
import { Button } from "../design/buttons.tsx";
import { IconButton, Titled } from "../design/controls.tsx";
import { Anchored, FloatingBar, type Question, QuestionPopover, Sheet } from "../design/overlays.tsx";
import { Explanation } from "../design/parts.tsx";
import { ModeChoice } from "../machines/backups/NewBackupSheet.tsx";
import type { BackupOptions, Job } from "../machines/jobs.ts";
import { loadOf, type Machine, roomiest } from "../proxmox/cluster.ts";
import type { Known, Session } from "../servers/session.ts";
import { StorageCards } from "../storages/StorageCards.tsx";
import { counted } from "../words/french.ts";
import { commonStorages, sentence, targetsOf } from "./crowd.ts";

/** What can be done with the machines that are chosen, all at once. */
export function CrowdBar({ session, known, machines, leave }: { session: Session; known: Known; machines: Machine[]; leave: () => void }) {
  const [isBackingUp, setBackingUp] = useState(false), isBusy = (id: number) => { const job = known.jobs[id]; return !!job && !job.failure; }, [starting, backedUp] = [targetsOf("start", machines, isBusy), targetsOf("backUp", machines, isBusy)];
  const launch = (job: Job, targets: Machine[]) => {
    for (const machine of targets) void session.launch(job, machine);
    leave();
  };
  const asking = (title: string, action: "reboot" | "shutdown") => <AskedButton title={title} machines={targetsOf(action, machines, isBusy)} perform={targets => launch({ is: "power", action }, targets)} />;
  return (
    <>
      <FloatingBar>
        <span>{counted(machines.length, "machine")}</span>
        <Button disabled={!starting.length} onClick={() => launch({ is: "power", action: "start" }, starting)}>Démarrer</Button>
        {asking("Redémarrer", "reboot")}
        {asking("Éteindre", "shutdown")}
        <Button disabled={!backedUp.length} onClick={() => setBackingUp(true)}>Sauvegarder…</Button>
        <IconButton icon={X} label="Ne plus rien choisir" isFilled={false} onClick={leave} />
      </FloatingBar>
      {isBackingUp && <CrowdBackupSheet session={session} machines={backedUp} close={() => setBackingUp(false)} launched={leave} />}
    </>
  );
}
function AskedButton({ title, machines, perform }: { title: string; machines: Machine[]; perform: (machines: Machine[]) => void }) {
  const [question, ask] = useState<Question>(), isOne = machines.length === 1, names = sentence(machines);
  return (
    <Anchored>
      {(anchor, hook) => (
        <span style={hook}>
          <Button disabled={!machines.length} onClick={() => ask({ text: `${title} ${isOne ? names : counted(machines.length, "machine")}\u00A0?`, consequence: isOne ? "Elle ne répondra plus pendant ce temps." : `${names} ne répondront plus pendant ce temps.`, confirmation: title, perform: () => perform(machines) })}>{title}</Button>
          <QuestionPopover anchor={anchor} question={question} close={() => ask(undefined)} />
        </span>
      )}
    </Anchored>
  );
}

/** One backup of each, one after the other: Proxmox would only make them wait for one another. */
function CrowdBackupSheet({ session, machines, close, launched }: { session: Session; machines: Machine[]; close: () => void; launched: () => void }) {
  const storages = commonStorages(machines.map(({ node }) => session.storagesFor(node, "backup"))), [storage, setStorage] = useState(() => roomiest(storages)?.name ?? ""), [mode, setMode] = useState<BackupOptions["mode"]>("snapshot"), running = machines.filter(loadOf);
  const confirm = () => {
    void (async () => { for (const machine of machines) await session.launch({ is: "backUp", options: { storage, mode, compression: "zstd", notes: machine.name, isProtected: false } }, machine); })();
    launched();
  };
  return (
    <Sheet icon={Archive} title={machines.length === 1 ? `Sauvegarder ${sentence(machines)}` : `Sauvegarder ${counted(machines.length, "machine")}`} confirmation="Sauvegarder" isReady={storages.length > 0} width={620} close={close} confirm={confirm}>
      <Titled title="Stockage">{storages.length ? <StorageCards storages={storages} value={storage} set={setStorage} /> : <Explanation>Aucun stockage n’accepte de sauvegardes de toutes ces machines.</Explanation>}</Titled>
      {running[0] && <ModeChoice kind={running.some(({ kind }) => kind === "container") ? "container" : "virtualMachine"} value={mode} set={setMode} isForSeveral={running.length > 1} />}
    </Sheet>
  );
}
