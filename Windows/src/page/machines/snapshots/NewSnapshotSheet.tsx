import { Camera } from "lucide-react";
import { type CSSProperties, useState } from "react";
import { CheckedField, ChoiceCards, Paragraph, Titled } from "../../design/controls.tsx";
import { amount } from "../../design/format.ts";
import { Sheet } from "../../design/overlays.tsx";
import { loadOf } from "../../proxmox/cluster.ts";
import { useMachine } from "../context.ts";
import { valueOf } from "../file.ts";
import styles from "./snapshots.module.css";

/** `Avant mise à jour` becomes `Avant-mise-a-jour`: people think in words, Proxmox takes neither spaces nor accents. */
export const spelled = (text: string): string =>
  text.replaceAll("œ", "oe").replaceAll("æ", "ae").normalize("NFD").replace(/\p{M}/gu, "").replace(/[\s\p{P}]/gu, character => (/[_-]/.test(character) ? character : "-")).replace(/[^a-z0-9_-]/gi, "");

/** Why a name will not do. @param taken those of the other snapshots of the machine */
export function snapshotNameFlaw(name: string, taken: string[]): string | undefined {
  if (!name) return undefined;
  if (taken.includes(name)) return "Ce nom est déjà pris";
  if (!/^[a-z]/i.test(name)) return "Un nom commence par une lettre";
  if (name.length > 40) return "40 caractères au plus";
  // Two sections of the configuration file.
  return ["current", "pending"].includes(name.toLowerCase()) ? "Proxmox garde ce nom pour lui" : undefined;
}

/** @param started once the snapshot is on its way */
export function NewSnapshotSheet({ close, started }: { close: () => void; started?: () => void }) {
  const { session, machine, state } = useMachine(), [name, setName] = useState(""), [notes, setNotes] = useState(""), [keepsMemory, setKeepsMemory] = useState(true);
  const flaw = snapshotNameFlaw(name, (valueOf(state.snapshots) ?? []).map(({ name }) => name));
  // Nothing to keep for a container, or a machine that is off.
  const memory = machine.kind === "virtualMachine" ? loadOf(machine)?.memory : undefined;
  const confirm = () => {
    void session.launch({ is: "takeSnapshot", name, notes: notes.trim(), keepsMemory: memory !== undefined && keepsMemory }, machine);
    started?.();
  };
  return (
    <Sheet icon={Camera} title="Prendre un instantané" confirmation="Prendre l’instantané" isReady={name.length > 1 && !flaw} width={520} close={close} confirm={confirm}>
      <Titled title="Nom"><CheckedField label="Nom" value={name} set={typed => setName(spelled(typed))} placeholder="avant-mise-a-jour" flaw={flaw} autoFocus /></Titled>
      {memory !== undefined && (
        <Titled title="Contenu">
          <ChoiceCards
            label="Contenu" narrowest={200} value={keepsMemory ? "all" : "disks"} set={content => setKeepsMemory(content === "all")}
            cards={[{ value: "all", title: "Disques et mémoire", detail: `${amount(memory)} de mémoire`, picture: <Contents hasMemory /> }, { value: "disks", title: "Disques", detail: "Sans la mémoire", picture: <Contents /> }]}
          />
        </Titled>
      )}
      <Titled title="Notes"><Paragraph label="Notes" value={notes} set={setNotes} /></Titled>
    </Sheet>
  );
}

const Contents = ({ hasMemory }: { hasMemory?: boolean }) => (
  <div className={styles.contents}>
    <div>
      <i />
      <i />
      <i />
    </div>
    <div style={{ "--chip": hasMemory ? "var(--memory)" : "var(--track)" } as CSSProperties} />
  </div>
);
