import { Archive, FileText, Lock, LockOpen, Pencil, Trash2 } from "lucide-react";
import { useEffect, useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { Switch } from "../../design/controls.tsx";
import { ago, amount, precise } from "../../design/format.ts";
import { Anchored, MoreMenu, type Question, QuestionPopover, Sheet } from "../../design/overlays.tsx";
import { Explanation, IconTile } from "../../design/parts.tsx";
import { annotate, deleteVolume, heldConfiguration, notesOf, protect, type Where } from "../../proxmox/calls.ts";
import { fileName, type Volume } from "../../proxmox/volumes.ts";
import { attempt, type Link } from "../../servers/link.ts";
import { explain } from "../../servers/refusal.ts";
import type { Session } from "../../servers/session.ts";
import { EditableNotes } from "../EditableNotes.tsx";
import { failureOf, type Reading, reading, valueOf } from "../file.ts";
import styles from "./backups.module.css";

type Props = {
  session: Session;
  volume: Volume;
  storage: Where;
  /** Whose it is, among those of several machines. */
  owner?: string;
  /** The machine has one under this name: a note that only says so says nothing. */
  machineName?: string | undefined;
  isComingBack?: boolean;
  /** Reads them again, once something about them has changed. */
  reload: () => Promise<void>;
  /** Nothing for a file nobody knows how to restore. */
  restore?: (() => void) | undefined;
};

/** A backup, and what can be done with it. */
export function BackupRow({ session, volume, storage, owner, machineName, isComingBack = false, reload, restore }: Props) {
  const { link } = session, [isEditing, setEditing] = useState(false), [isReading, setReading] = useState(false), [question, setQuestion] = useState<Question>(), [isLeaving, setLeaving] = useState(false), [refusal, setRefusal] = useState<string>();
  /** What was just asked for, until the server says so too. */
  const [protection, setProtection] = useState<boolean>(), isProtected = protection ?? volume.isProtected, { createdAt, size, notes } = volume;
  const keep = async (wanted: boolean) => {
    setProtection(wanted);
    const answer = await attempt(() => protect(link, storage, volume.id, wanted));
    setRefusal("refusal" in answer ? explain(answer.refusal) : undefined);
    await reload();
    setProtection(undefined);
  };
  const remove = async () => {
    setLeaving(true);
    setRefusal(await session.run(() => deleteVolume(link, storage, volume.id)));
    await reload();
    setLeaving(false);
  };
  const facts = [owner ? createdAt && precise(createdAt) : createdAt && ago(createdAt), amount(size), !owner && storage.name, volume.isEncrypted && "chiffrée"].filter(Boolean);
  return (
    <div className={styles.row} inert={isLeaving}>
      <div>
        <IconTile icon={Archive} tint={isLeaving || isComingBack ? "var(--accent)" : volume.check === "failed" ? "var(--danger)" : undefined} />
        <div className={styles.words}>
          <b>{owner ?? (createdAt ? precise(createdAt) : fileName(volume.id))}</b>
          <div className={styles.facts}>
            {isLeaving || isComingBack ? <span style={{ color: "var(--accent)" }}>{isLeaving ? "Suppression en cours" : "Restauration en cours"}</span> : facts.map(fact => <span key={String(fact)}>{fact}</span>)}
            {volume.check && <span style={{ color: volume.check === "ok" ? "var(--good)" : "var(--danger)" }}>{volume.check === "ok" ? "Vérifiée" : "Abîmée"}</span>}
          </div>
          <EditableNotes notes={notes === machineName ? "" : notes} isEditing={isEditing} close={() => setEditing(false)} read={() => notesOf(link, storage, volume.id)} save={async text => { await annotate(link, storage, volume.id, text); await reload(); }} />
        </div>
        <Anchored>
          {(anchor, hook) => (
            <div className={styles.actions} style={hook}>
              <span className={styles.lock} data-on={isProtected} title="Empêche Proxmox de supprimer cette sauvegarde, même quand il fait de la place">
                {isProtected ? <Lock size={14} strokeWidth={2} aria-hidden /> : <LockOpen size={14} strokeWidth={2} aria-hidden />}
                <Switch label="Empêcher la suppression" isOn={isProtected} set={wanted => void keep(wanted)} />
              </span>
              {/* Another machine can be made of it whatever this one is doing. */}
              {restore && <Button onClick={restore}>Restaurer</Button>}
              <MoreMenu
                label="Autres actions"
                families={[
                  [{ title: "Lire la configuration", icon: FileText, choose: () => setReading(true) }, { title: notes ? "Modifier les notes" : "Ajouter des notes", icon: Pencil, choose: () => setEditing(true) }],
                  [{ title: isProtected ? "Supprimer (protégée)" : "Supprimer", icon: Trash2, isDangerous: true, isOff: isProtected, choose: () => setQuestion({ text: "Supprimer cette sauvegarde\u00A0?", consequence: `${amount(size)} effacés pour de bon sur ${storage.name}.`, confirmation: "Supprimer", perform: () => void remove() }) }],
                ]}
              />
              <QuestionPopover anchor={anchor} question={question} close={() => setQuestion(undefined)} />
            </div>
          )}
        </Anchored>
      </div>
      {refusal && <div style={{ paddingLeft: 44 }}><Explanation>{refusal}</Explanation></div>}
      {isReading && <HeldConfigurationSheet link={link} storage={storage} volume={volume} close={() => setReading(false)} />}
    </div>
  );
}

/** How the machine was set up when it was backed up, as Proxmox wrote it. */
export function HeldConfigurationSheet({ link, storage, volume, close }: { link: Link; storage: Where; volume: Volume; close: () => void }) {
  const [held, setHeld] = useState<Reading<string>>(), text = valueOf(held), failure = failureOf(held);
  useEffect(() => void reading(() => heldConfiguration(link, storage, volume.id)).then(setHeld), [link, volume.id]);
  return (
    <Sheet icon={FileText} title={volume.createdAt ? `Configuration du ${precise(volume.createdAt)}` : "Configuration"} width={640} close={close} aside={text && <Button weight="quiet" onClick={() => void navigator.clipboard.writeText(text)}>Copier</Button>}>
      {failure && <Explanation>{failure}</Explanation>}
      {/* The values of the options stand out from their names, and from the comments. */}
      {text !== undefined && <div className={styles.held}>{text.split("\n").map((line, index) => { const at = line.startsWith("#") ? -1 : line.indexOf(":"); return <div key={index}>{at < 0 ? line || "\u00A0" : <>{line.slice(0, at)}<b>{line.slice(at)}</b></>}</div>; })}</div>}
    </Sheet>
  );
}
