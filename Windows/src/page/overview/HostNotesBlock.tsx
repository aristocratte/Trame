import { Plus } from "lucide-react";
import { useEffect, useState } from "react";
import { Button } from "../design/buttons.tsx";
import { Paragraph } from "../design/controls.tsx";
import { Block, Explanation } from "../design/parts.tsx";
import { type Reading, reading, valueOf } from "../machines/file.ts";
import { Readable } from "../machines/summary/NotesBlock.tsx";
import { type HostNotes, readingHostNotes, writeHostNotes } from "../proxmox/hostNotes.ts";
import { attempt, type Link } from "../servers/link.ts";
import { explain } from "../servers/refusal.ts";

/** What there is to know about a host, in its owner's words. */
export function HostNotesBlock({ link, node }: { link: Link; node: string }) {
  const [read, setRead] = useState<Reading<HostNotes>>(), /** What is being typed, over what had been read then. */ [draft, setDraft] = useState<{ text: string; known: HostNotes }>(), [refusal, setRefusal] = useState<string>(), notes = valueOf(read);
  const load = async () => setRead(await reading(() => readingHostNotes(link, node)));
  useEffect(() => void load(), [link, node]);
  const leave = () => { setDraft(undefined); setRefusal(undefined); };
  const save = async ({ text, known }: NonNullable<typeof draft>) => {
    const answer = await attempt(() => writeHostNotes(link, node, text.trim(), known));
    // What was typed stays.
    if ("refusal" in answer) return setRefusal(explain(answer.refusal));
    await load();
    leave();
  };
  const write = notes && (() => setDraft({ text: notes.text, known: notes }));
  return (
    <Block title="Notes" actions={draft ? <div style={{ display: "flex", gap: 8 }}><Button weight="quiet" onClick={leave}>Annuler</Button><Button weight="primary" disabled={draft.text.trim() === draft.known.text} onClick={() => void save(draft)}>Enregistrer</Button></div> : notes?.text && <div style={{ marginRight: -12 }}><Button weight="quiet" onClick={write}>Modifier</Button></div>}>
      {refusal && <Explanation>{refusal}</Explanation>}
      {draft ? <Paragraph label="Notes" rows={4} value={draft.text} set={text => setDraft({ ...draft, text })} placeholder="Où est ce serveur, à quoi il sert…" autoFocus />
        : read && "failure" in read ? <Explanation>{read.failure}</Explanation>
        : notes && (notes.text ? <Readable source={notes.text} /> : <div><Button icon={Plus} onClick={write}>Écrire une note</Button></div>)}
    </Block>
  );
}
