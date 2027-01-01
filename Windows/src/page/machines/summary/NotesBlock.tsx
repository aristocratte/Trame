import { Plus, SquarePen, Tag, X } from "lucide-react";
import { useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { Paragraph, TextField } from "../../design/controls.tsx";
import { Note } from "../../design/Note.tsx";
import { Block } from "../../design/parts.tsx";
import { settings } from "../../proxmox/configuration/settings.ts";
import { useMachine } from "../context.ts";
import { configurationOf, valueOf } from "../file.ts";
import styles from "../machine.module.css";
import { FoundArea, MarkOf } from "../marks.tsx";
import { option } from "../option.ts";

const notes = option(settings.notes, "Notes", SquarePen, "description commentaire markdown mémo"), tags = option(settings.tags, "Étiquettes", Tag, "tags mots-clés classer");
export const summaryOptions = [notes, tags];

/** What the machine is for, in its owner's words, and what it is filed under. */
export function NotesBlock() {
  const { file, state } = useMachine(), [isWriting, setWriting] = useState(false), text = configurationOf(state).get(settings.notes);
  const actions = isWriting ? <Button weight="quiet" onClick={() => setWriting(false)}>Aperçu</Button> : text.trim() && <Button weight="quiet" onClick={() => setWriting(true)}>Modifier</Button>;
  return (
    <Block title="Notes" count={<MarkOf of={notes} />} actions={actions && <div style={{ marginRight: -12 }}>{actions}</div>}>
      {valueOf(state.setup) && (
        <>
          {(isWriting || text.trim()) && (
            <FoundArea options={[notes]}>
              {isWriting ? <Paragraph label="Notes" value={text} set={value => file.set(settings.notes, value)} placeholder="À quoi sert cette machine ?" rows={4} autoFocus /> : <Readable source={text} />}
            </FoundArea>
          )}
          <FoundArea options={[tags]}>
            <Tags {...(isWriting || text.trim() ? {} : { write: () => setWriting(true) })} />
          </FoundArea>
        </>
      )}
    </Block>
  );
}

/** Its opening, when it is long, and the rest one press away. */
export function Readable({ source }: { source: string }) {
  const [isUnfolded, setUnfolded] = useState(false), isLong = source.length > 620, end = source.indexOf("\n", 480);
  return (
    <>
      <Note source={isLong && !isUnfolded ? source.slice(0, end < 0 ? 620 : end) : source} />
      {isLong && <Button weight="quiet" style={{ marginLeft: -12, marginTop: 4 }} onClick={() => setUnfolded(!isUnfolded)}>{isUnfolded ? "Réduire" : "Tout lire"}</Button>}
    </>
  );
}

/** What Proxmox takes as a tag. */
const isTag = (name: string) => /^[a-z0-9_][a-z0-9_\-+.]*$/i.test(name);

/** The words a machine is filed under: one to take away, others to add. @param write the way to a first note, on the same line as long as there is none */
function Tags({ write }: { write?: () => void }) {
  const { file, state, cluster, machine } = useMachine(), own = configurationOf(state).get(settings.tags), [typed, setTyped] = useState<string>();
  const set = (next: string[]) => file.set(settings.tags, next), names = typed?.split(/[,;\s]+/).filter(Boolean) ?? [], has = (name: string) => own.some(tag => tag.toLowerCase() === name.toLowerCase());
  const add = (added: string[]) => {
    if (!added.length || !added.every(isTag)) return;
    // Proxmox does not tell `Web` from `web`: what is already there is not added twice.
    set([...own, ...added.filter(name => !has(name))]);
    setTyped("");
  };
  // Those of the other machines, the most used first.
  const uses = new Map<string, number>();
  for (const other of cluster.machines) if (other.id !== machine.id) for (const tag of other.tags) uses.set(tag, (uses.get(tag) ?? 0) + 1);
  const offered = [...uses].sort((a, b) => b[1] - a[1]).map(([tag]) => tag).filter(tag => !has(tag) && tag.toLowerCase().includes((names.at(-1) ?? "").toLowerCase())).slice(0, 6);
  return (
    <div className={styles.column} style={{ gap: 8 }}>
      <div className={styles.tags}>
        {write && <Button icon={SquarePen} onClick={write}>Écrire une note</Button>}
        {own.map(tag => (
          <span key={tag}>
            {tag}
            <button type="button" aria-label={`Retirer l’étiquette ${tag}`} title="Retirer" onClick={() => set(own.filter(other => other !== tag))}><X size={12} strokeWidth={2.6} /></button>
          </span>
        ))}
        {typed === undefined && <Button icon={Plus} aria-label="Ajouter une étiquette" onClick={() => setTyped("")}>Étiquette</Button>}
        <MarkOf of={tags} />
      </div>
      {typed !== undefined && (
        <>
          <TextField
            label="Nouvelle étiquette" value={typed} set={setTyped} placeholder="Étiquette" autoFocus isRefused={!names.every(isTag)}
            title={names.every(isTag) ? undefined : "Des lettres sans accent, des chiffres, et _ - + ."}
            onKeyDown={event => { if (event.key === "Enter") add(names); if (event.key === "Escape") setTyped(undefined); }} onBlur={() => !typed && setTyped(undefined)}
          />
          <div className={styles.tags}>{offered.map(tag => <Button key={tag} weight="quiet" icon={Plus} onMouseDown={event => event.preventDefault()} onClick={() => add([tag])}>{tag}</Button>)}</div>
        </>
      )}
    </div>
  );
}
