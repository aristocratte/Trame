import { Minus, Plus, X } from "lucide-react";
import { useEffect, useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { CheckedField, IconButton } from "../../design/controls.tsx";
import { OptionRow } from "../marks.tsx";
import type { Option } from "../option.ts";
import { fingerprintOf, keyLines, kindOf, readKey, readKeys, withKeys, withoutKey } from "./keys.ts";
import styles from "./options.module.css";

/** Who may enter a machine without a password. @param keys one a line */
export function KeyList({ option, keys, set, startsAdding = false }: { option: Option<string>; keys: string; set: (keys: string) => void; startsAdding?: boolean }) {
  const [isAdding, setAdding] = useState(startsAdding), [typed, setTyped] = useState(""), read = readKeys(typed);
  const close = () => {
    setAdding(false);
    setTyped("");
  };
  const add = () => {
    if (!read) return;
    set(withKeys(keys, read));
    close();
  };
  const flaw = !typed || read ? undefined : typed.includes("PRIVATE KEY") ? "C’est la clé privée, à ne donner à personne. Il faut celle du fichier .pub" : "Une clé publique entière, comme dans un fichier .pub";
  return (
    <div>
      <OptionRow option={option}><Button icon={Plus} disabled={isAdding} onClick={() => setAdding(true)}>Ajouter une clé</Button></OptionRow>
      {isAdding && (
        <div className={styles.adding}>
          <CheckedField isCode autoFocus label="Nouvelle clé publique" value={typed} set={setTyped} placeholder="ssh-ed25519 AAAA… nom" flaw={flaw} onKeyDown={event => { if (event.key === "Enter") { event.preventDefault(); add(); } }} />
          <Button disabled={!read} onClick={add}>Ajouter</Button>
          <IconButton icon={X} label="Annuler" onClick={close} />
        </div>
      )}
      {keyLines(keys).map((line, index) => <KeyRow key={line} line={line} remove={() => set(withoutKey(keys, index))} />)}
    </div>
  );
}

/** Whose key it is, and enough to tell it from another. */
function KeyRow({ line, remove }: { line: string; remove: () => void }) {
  const key = readKey(line), [fingerprint, setFingerprint] = useState("");
  useEffect(() => {
    if (key) void fingerprintOf(key).then(setFingerprint);
  }, [line]);
  return (
    <div className={styles.key}>
      <span>
        <b>{key ? key.comment || "Sans nom" : line}</b>
        <small>{key ? `${kindOf(key)}\u2003${fingerprint}` : "Illisible ici"}</small>
      </span>
      <IconButton icon={Minus} label="Retirer cette clé" onClick={remove} />
    </div>
  );
}
