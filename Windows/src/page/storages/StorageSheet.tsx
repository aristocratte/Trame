import { Play, Server } from "lucide-react";
import { useEffect, useState } from "react";
import { Button } from "../design/buttons.tsx";
import { Advanced, AnswerRow, CheckedField, Switch, TextField, Titled, Toggles } from "../design/controls.tsx";
import { Sheet } from "../design/overlays.tsx";
import { Explanation } from "../design/parts.tsx";
import type { Cluster } from "../proxmox/cluster.ts";
import { keepsAll } from "../proxmox/retention.ts";
import { addStorage, candidatesFor, changeStorage, type Definition, fixedOptions } from "../proxmox/storages.ts";
import { attempt } from "../servers/link.ts";
import { explain } from "../servers/refusal.ts";
import type { Session } from "../servers/session.ts";
import { withDe } from "../words/french.ts";
import { allKinds, kindOf, type Question, queryFor, type StorageKind, storageKinds } from "./kinds.ts";
import { RetentionField } from "./RetentionField.tsx";
import styles from "./storages.module.css";

const newStorage: Definition = { id: "", kind: "nfs", isOn: true, contents: storageKinds.nfs.usual, nodes: [], isShared: false, retention: undefined, options: {} };

/** Sets up a storage, or changes one that is there. @param known the one that changes, nothing for a new one @param sleeping those that are switched off: nothing else shows them */
export function StorageSheet({ session, cluster, known, sleeping = [], close }: { session: Session; cluster: Cluster; known?: Definition | undefined; sleeping?: Definition[]; close: () => void }) {
  const [storage, setStorage] = useState(known ?? newStorage), [password, setPassword] = useState(""), [found, setFound] = useState<string[]>([]), [failure, setFailure] = useState<string>(), [isSending, setSending] = useState(false), { link } = session;
  const { id, kind, options, contents } = storage, words = kindOf(kind), isNew = !known, change = (news: Partial<Definition>) => setStorage(storage => ({ ...storage, ...news })), query = JSON.stringify(isNew ? queryFor(kind, options, password) : undefined);
  const nameFlaw = !id ? undefined : cluster.storages.some(({ name }) => name === id) ? "Un stockage porte déjà ce nom" : /^[a-z][\w.-]*[a-z0-9]$/i.test(id) ? undefined : id.length === 1 ? "Deux caractères au moins" : "Lettres, chiffres et tirets";
  const isReady = !isSending && (!isNew || (!!id && !nameFlaw)) && words.questions.every(({ name, isNeeded }) => !isNeeded || options[name]) && !(isNew && kind === "pbs" && !password);
  useEffect(() => {
    setFound([]);
    const asked = query && (JSON.parse(query) as Record<string, string>), node = cluster.nodes.find(({ load }) => load)?.id;
    if (!asked || !node) return;
    let isOver = false;
    // What is there to choose from, once enough has been typed to ask.
    const timer = setTimeout(() => void attempt(() => candidatesFor(link, node, kind, asked)).then(answer => !isOver && "value" in answer && setFound(answer.value)), 600);
    return () => { isOver = true; clearTimeout(timer); };
  }, [kind, query]);
  const choose = (kind: StorageKind) => {
    // An address goes along from one kind to another.
    const names = new Set(storageKinds[kind].questions.map(({ name }) => name));
    change({ kind, contents: storageKinds[kind].usual, options: Object.fromEntries(Object.entries(options).filter(([name]) => names.has(name))) });
  };
  /** What was typed stays with the reason: a wrong address is no reason to start again. */
  const send = async (ask: () => Promise<void>) => {
    setSending(true);
    const answer = await attempt(ask);
    await session.refresh();
    setSending(false);
    if ("refusal" in answer) setFailure(explain(answer.refusal));
    else close();
  };
  const ask = (question: Question) => (
    <Titled key={question.name} title={question.title}>
      {!isNew && fixedOptions.has(question.name) ? <span title="Un stockage ne change pas d’endroit. Ajoutez-en un autre." style={{ userSelect: "text" }}>{options[question.name]}</span> : (
        <>
          <TextField label={question.title} value={options[question.name] ?? ""} set={value => change({ options: { ...options, [question.name]: value } })} placeholder={question.prompt} />
          {question.isFound && found.length > 0 && <div className={styles.found}>{found.map(candidate => <Button key={candidate} onClick={() => change({ options: { ...options, [question.name]: candidate } })}>{candidate}</Button>)}</div>}
        </>
      )}
    </Titled>
  );
  return (
    <Sheet icon={words.icon} title={isNew ? "Nouveau stockage" : `Réglages ${withDe(id)}`} confirmation={isNew ? "Ajouter" : "Enregistrer"} isReady={isReady} width={620} close={close} confirm={() => { void send(() => (known ? changeStorage(link, known, storage, password) : addStorage(link, storage, password))); return false; }}>
      {failure && <Explanation>{failure}</Explanation>}
      {sleeping.length > 0 && <Titled title="Suspendus">{sleeping.map(asleep => <AnswerRow key={asleep.id} icon={kindOf(asleep.kind).icon} title={asleep.id}><Button icon={Play} onClick={() => void send(() => changeStorage(link, asleep, { ...asleep, isOn: true }))}>Reprendre</Button></AnswerRow>)}</Titled>}
      {isNew && (
        <>
          <Titled title="Genre"><div role="radiogroup" aria-label="Genre" className={styles.kinds}>{allKinds.map(name => { const { title, icon: Icon, help } = storageKinds[name]; return <button key={name} type="button" role="radio" aria-checked={name === kind} title={help} onClick={() => choose(name)}><Icon size={15} strokeWidth={1.9} aria-hidden />{title}</button>; })}</div></Titled>
          <Titled title="Nom"><CheckedField label="Nom" value={id} set={id => change({ id })} placeholder="nas" flaw={nameFlaw} /></Titled>
        </>
      )}
      {words.questions.filter(({ isFine }) => !isFine).flatMap(question => [ask(question), ...(words.hasPassword && question.name === "username" ? [<Titled key="password" title="Mot de passe"><TextField label="Mot de passe" type="password" autoComplete="new-password" value={password} set={setPassword} placeholder={isNew ? "" : "Inchangé"} /></Titled>] : [])])}
      <Titled title="Ce qu’on y met"><Toggles label="Ce qu’on y met" choices={words.contents} values={contents} set={contents => change({ contents })} /></Titled>
      <Advanced>
        {words.questions.filter(({ isFine }) => isFine).map(ask)}
        {cluster.nodes.length > 1 && (
          <>
            <Titled title="Serveurs qui le voient"><Toggles label="Serveurs qui le voient" choices={cluster.nodes.map(({ id }) => ({ value: id, title: id }))} values={storage.nodes.length ? storage.nodes : cluster.nodes.map(({ id }) => id)} set={nodes => change({ nodes: nodes.length === cluster.nodes.length ? [] : nodes })} /></Titled>
            {words.maybeShared && <AnswerRow icon={Server} title="Le même sur tous les serveurs" help={"shared\u00A0: pour un dossier déjà partagé par ailleurs. Proxmox ne copie rien d’un serveur à l’autre."}><Switch label="Le même sur tous les serveurs" isOn={storage.isShared} set={isShared => change({ isShared })} /></AnswerRow>}
          </>
        )}
        {contents.includes("backup") && <Titled title="Sauvegardes à garder pour chaque machine, sauf avis contraire"><RetentionField retention={storage.retention ?? {}} set={retention => change({ retention: keepsAll(retention) ? undefined : retention })} /></Titled>}
      </Advanced>
    </Sheet>
  );
}
