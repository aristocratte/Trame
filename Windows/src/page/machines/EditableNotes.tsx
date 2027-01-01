import { useEffect, useState } from "react";
import { Button } from "../design/buttons.tsx";
import { Paragraph } from "../design/controls.tsx";
import { Explanation } from "../design/parts.tsx";
import { attempt } from "../servers/link.ts";
import { explain } from "../servers/refusal.ts";
import { type Reading, reading, valueOf } from "./file.ts";
import styles from "./machine.module.css";

type Props = {
  /** What shows while nobody changes them. */
  notes: string;
  isEditing: boolean;
  close: () => void;
  /** The whole of them, since what shows can be cut: saving what was not read would erase it. */
  read: () => Promise<string>;
  save: (notes: string) => Promise<unknown>;
};

/** Notes to read, and to change where they are. */
export function EditableNotes({ notes, isEditing, close, read, save }: Props) {
  const [original, setOriginal] = useState<Reading<string>>(), [draft, setDraft] = useState(""), [isSaving, setSaving] = useState(false), [refusal, setRefusal] = useState<string>();
  useEffect(() => {
    setOriginal(undefined);
    setRefusal(undefined);
    if (isEditing) void reading(read).then(whole => { setDraft(valueOf(whole) ?? ""); setOriginal(whole); });
  }, [isEditing]);
  // It takes a fraction of a second to read them: nothing moves until then.
  if (!isEditing || !original) return notes ? <p className={styles.notes}>{notes}</p> : null;

  const write = async () => {
    setSaving(true);
    const answer = await attempt(() => save(draft.trim()));
    setSaving(false);
    if ("refusal" in answer) setRefusal(explain(answer.refusal));
    else close();
  };
  return (
    <div className={styles.editor} onKeyDown={event => event.key === "Escape" && close()}>
      {"failure" in original ? <Explanation>{original.failure}</Explanation> : <Paragraph label="Notes" value={draft} set={setDraft} autoFocus />}
      {refusal && <Explanation>{refusal}</Explanation>}
      <div>
        <Button weight="primary" disabled={isSaving || !("value" in original) || original.value === draft} onClick={() => void write()}>Enregistrer</Button>
        <Button weight="quiet" disabled={isSaving} onClick={close}>Annuler</Button>
      </div>
    </div>
  );
}
