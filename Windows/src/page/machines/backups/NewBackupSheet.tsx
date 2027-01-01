import { Archive, Lock, Minimize2 } from "lucide-react";
import { useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { AnswerRow, ChoiceCards, Paragraph, Switch, Titled } from "../../design/controls.tsx";
import { amount } from "../../design/format.ts";
import { Sheet } from "../../design/overlays.tsx";
import { Explanation } from "../../design/parts.tsx";
import { free, loadOf, type Machine, roomiest } from "../../proxmox/cluster.ts";
import { StorageCards } from "../../storages/StorageCards.tsx";
import { withDe } from "../../words/french.ts";
import { useMachine } from "../context.ts";
import { valueOf } from "../file.ts";
import type { BackupOptions } from "../jobs.ts";
import styles from "./backups.module.css";

export const compressions = [{ value: "zstd", title: "Zstandard" }, { value: "lzo", title: "LZO" }, { value: "gzip", title: "Gzip" }, { value: "0", title: "Aucune" }] as const;

/** @param started once the backup is on its way */
export function NewBackupSheet({ close, started }: { close: () => void; started?: () => void }) {
  const { session, machine, state } = useMachine(), storages = session.storagesFor(machine.node, "backup"), last = valueOf(state.backups)?.[0], expected = last?.volume.size;
  const [options, setOptions] = useState<BackupOptions>({
    // Where the last one went, or where there is the most room. Its name in the notes tells what the backup was, long after the machine is gone.
    storage: (storages.find(({ id }) => id === last?.storage.id) ?? roomiest(storages))?.name ?? "", mode: "snapshot", compression: "zstd", notes: machine.name, isProtected: false,
  });
  const change = (news: Partial<BackupOptions>) => setOptions({ ...options, ...news }), usage = storages.find(({ name }) => name === options.storage)?.usage;
  const obstacle = !storages.length ? `Aucun stockage ${withDe(machine.node)} n’accepte de sauvegardes.` : expected && usage && free(usage) < expected ? `La dernière sauvegarde faisait ${amount(expected)}\u00A0: il n’y a plus assez de place ici.` : undefined;
  const confirm = () => {
    void session.launch({ is: "backUp", options: { ...options, notes: options.notes.trim() } }, machine);
    started?.();
  };
  return (
    <Sheet icon={Archive} title={`Sauvegarder ${machine.name}`} confirmation="Sauvegarder" isReady={storages.length > 0} width={620} close={close} confirm={confirm}>
      <Titled title="Stockage">
        {storages.length > 0 && <StorageCards storages={storages} added={expected} value={options.storage} set={storage => change({ storage })} />}
        {obstacle && <Explanation>{obstacle}</Explanation>}
      </Titled>
      {/* A machine that is off has nothing to interrupt. */}
      {loadOf(machine) && <ModeChoice kind={machine.kind} value={options.mode} set={mode => change({ mode })} />}
      <Titled title="Notes"><Paragraph label="Notes" rows={1} value={options.notes} set={notes => change({ notes })} /></Titled>
      <div>
        <AnswerRow icon={Lock} title="Empêcher la suppression"><Switch label="Empêcher la suppression" isOn={options.isProtected} set={isProtected => change({ isProtected })} /></AnswerRow>
        <AnswerRow icon={Minimize2} title="Compression"><Segments label="Compression" choices={[...compressions]} value={options.compression} choose={compression => change({ compression })} /></AnswerRow>
      </div>
    </Sheet>
  );
}

type Mode = BackupOptions["mode"];

/** @param isForSeveral the same one goes for all of them */
export const ModeChoice = ({ kind, value, set, isForSeveral = false }: { kind: Machine["kind"]; value: Mode; set: (mode: Mode) => void; isForSeveral?: boolean }) => (
  <Titled title={isForSeveral ? "Pendant la copie, chaque machine" : "Pendant la copie, la machine"}>
    <ChoiceCards
      label="Pendant la copie" narrowest={160} value={value} set={set}
      cards={[
        { value: "snapshot", title: "Continue", help: "Mode snapshot\u00A0: aucune interruption", picture: <ModePicture mode="snapshot" kind={kind} /> },
        { value: "suspend", title: "Fait une pause", help: "Mode suspend\u00A0: la machine est figée un moment", picture: <ModePicture mode="suspend" kind={kind} /> },
        { value: "stop", title: "S’éteint", help: kind === "container" ? "Mode stop\u00A0: la copie la plus sûre, le conteneur est éteint jusqu’à la fin" : "Mode stop\u00A0: la copie la plus sûre, la machine redémarre dès que la copie a commencé", picture: <ModePicture mode="stop" kind={kind} /> },
      ]}
    />
  </Titled>
);

const heights = [0.55, 0.8, 0.45, 0.95, 0.65, 0.85, 0.5, 0.75];

function ModePicture({ mode, kind }: { mode: Mode; kind: Machine["kind"] }) {
  // The copy is being made from the 7th stroke to the 19th.
  const isPaused = (stroke: number) => mode === "suspend" && stroke >= 6 && stroke < 10;
  // A virtual machine starts again as soon as the copy has begun, a container only once it is over.
  const isOff = (stroke: number) => mode === "stop" && stroke >= 5 && stroke < (kind === "container" ? 20 : 11);
  return (
    <div className={styles.mode}>
      <span>
        {Array.from({ length: 24 }, (_, stroke) => <i key={stroke} style={isOff(stroke) ? { height: 4, background: "var(--track)" } : isPaused(stroke) ? { height: 4, background: "var(--warning)" } : { height: 24 * heights[stroke % heights.length]! }} />)}
      </span>
      <i />
    </div>
  );
}
