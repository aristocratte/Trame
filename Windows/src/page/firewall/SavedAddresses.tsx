import { Pencil, Plus, SquareStack, Tag, X } from "lucide-react";
import { useState } from "react";
import { Button, Segments } from "../design/buttons.tsx";
import { CheckedField, IconButton, TextField, Titled } from "../design/controls.tsx";
import { Sheet } from "../design/overlays.tsx";
import { Block, ListRow } from "../design/parts.tsx";
import type { AddressSet, Alias, Entry, Firewall, WallChange } from "../proxmox/firewall.ts";
import { addressInSet, checkedName, Flaw, flawIn, oneAddress } from "./address.ts";
import type { FirewallDesk } from "./desk.ts";
import styles from "./firewall.module.css";
import { RemoveButton } from "./RulesBlock.tsx";

/** Something addresses are saved under: an alias for one, a set for several. */
type Saved = { is: "alias"; alias: Alias } | { is: "set"; set: AddressSet };
const nameOf = (saved: Saved) => (saved.is === "alias" ? saved.alias.name : saved.set.name);

type Props = {
  desk: FirewallDesk; firewall: Firewall;
  /** What becomes of the rules that use a name, `bureau` or `+maison`, without it. Nothing when there is none. */
  use: (name: string) => string | undefined;
  /** Where a name is used, when that is not on the page. */
  place?: (name: string) => string | undefined;
  /** What Proxmox does by itself with a set of this name. */
  meaning?: (set: AddressSet) => string | undefined;
};

/** The names people have given to addresses, to use them in rules. */
export function SavedAddressesBlock({ desk, firewall: { aliases, sets }, use, place = () => undefined, meaning = () => undefined }: Props) {
  const [opened, open] = useState<{ saved?: Saved }>(), all: Saved[] = [...aliases.map(alias => ({ is: "alias" as const, alias })), ...sets.map(set => ({ is: "set" as const, set }))], reference = (saved: Saved) => (saved.is === "set" ? "+" : "") + nameOf(saved);
  const details = (saved: Saved) => (saved.is === "alias" ? [saved.alias.address, place(saved.alias.name), saved.alias.comment] : [meaning(saved.set), ...(saved.set.entries.length ? saved.set.entries.map(({ address, isExcluded }) => (isExcluded ? `sauf ${address}` : address)) : ["Vide"]), place(`+${saved.set.name}`), saved.set.comment]);
  return (
    <Block title="Adresses enregistrées" count={all.length || undefined} actions={<Button icon={Plus} onClick={() => open({})}>Enregistrer une adresse</Button>}>
      {all.length > 0 && (
        <div>
          {all.map(saved => (
            <ListRow key={reference(saved)} icon={saved.is === "alias" ? Tag : SquareStack} title={nameOf(saved)} detail={details(saved).filter(Boolean).join("\u2003")}>
              <IconButton icon={Pencil} label="Modifier" isFilled={false} onClick={() => open({ saved })} />
              <RemoveButton question={`Supprimer ${nameOf(saved)}\u00A0?`} consequence={use(reference(saved))} perform={() => desk.ask([{ is: saved.is === "alias" ? "removeAlias" : "removeSet", name: nameOf(saved) }])} />
            </ListRow>
          ))}
        </div>
      )}
      {opened && <SavedAddressSheet desk={desk} saved={opened.saved} isUsed={!!opened.saved && use(reference(opened.saved)) !== undefined} close={() => open(undefined)} />}
    </Block>
  );
}

const isSame = (a: Entry, b: Entry) => a.address === b.address && a.isExcluded === b.isExcluded && a.comment === b.comment;
const tried = <Value,>(check: () => Value): Value | undefined => { try { return check(); } catch (error) { if (error instanceof Flaw) return undefined; throw error; } };

/** Gives a name to an address or to several, or changes what a name stands for. @param isUsed Proxmox does not follow a new name into the rules: one they use has to stay */
function SavedAddressSheet({ desk, saved, isUsed, close }: { desk: FirewallDesk; saved: Saved | undefined; isUsed: boolean; close: () => void }) {
  const old = saved?.is === "set" ? saved.set : undefined, former = saved?.is === "alias" ? saved.alias : undefined, [isSet, setIsSet] = useState(!!old), [name, setName] = useState(saved ? nameOf(saved) : ""), [address, setAddress] = useState(former?.address ?? "");
  const [entries, setEntries] = useState<Entry[]>(old?.entries ?? []), [typed, setTyped] = useState(""), [comment, setComment] = useState((old ?? former)?.comment ?? "");
  // Aliases and sets live apart: one of each may have the same name.
  const checked = () => checkedName(name, (isSet ? desk.firewall.sets : desk.firewall.aliases).map(({ name }) => name).filter(other => !saved || other !== nameOf(saved))), typedFlaw = flawIn(() => {
    const address = addressInSet(typed);
    if (entries.some(entry => entry.address === address)) throw new Flaw(`${address} y est déjà`);
  });
  const add = () => {
    if (!typed || typedFlaw) return;
    setEntries([...entries, { address: addressInSet(typed), isExcluded: false, comment: "" }]);
    setTyped("");
  };
  /** Nothing as long as something is missing or wrong. */
  const changes = tried((): WallChange[] | undefined => {
    const own = checked();
    if (!isSet) {
      const alias = { name: own, address: oneAddress(address), comment };
      if (!former) return [{ is: "addAlias", alias }];
      return alias.name === former.name && alias.address === former.address && alias.comment === former.comment ? [] : [{ is: "replaceAlias", name: former.name, alias }];
    }
    if (!old) return entries.length ? [{ is: "addSet", name: own, comment }, ...entries.map(entry => ({ is: "addAddress" as const, entry, set: own }))] : undefined;
    // What goes first, so that an address can come back excluded.
    return [
      ...old.entries.filter(entry => !entries.some(other => isSame(entry, other))).map(({ address }) => ({ is: "removeAddress" as const, address, set: old.name })), ...entries.filter(entry => !old.entries.some(other => isSame(entry, other))).map(entry => ({ is: "addAddress" as const, entry, set: old.name })),
      ...(own === old.name && comment === old.comment ? [] : [{ is: "renameSet" as const, name: old.name, to: own, comment }]),
    ];
  });
  const nameField = <Titled title="Nom"><CheckedField label="Nom" title={isUsed ? "Des règles s’en servent sous ce nom" : undefined} value={name} set={setName} placeholder={isSet ? "maison" : "bureau"} flaw={name.length < 2 ? undefined : flawIn(checked)} disabled={isUsed} /></Titled>;
  const edit = (index: number, news: Partial<Entry>) => setEntries(entries.map((entry, other) => (other === index ? { ...entry, ...news } : entry)));
  return (
    <Sheet icon={isSet ? SquareStack : Tag} title={saved ? nameOf(saved) : "Enregistrer une adresse"} confirmation="Enregistrer" isReady={!!changes?.length && (!typed || !isSet)} close={close} confirm={() => changes && desk.ask(changes)}>
      {!saved && <div style={{ display: "flex" }} title="Proxmox appelle la première un alias, les autres un ensemble (IPSet)."><Segments label="Combien" choices={[{ value: "one", title: "Une adresse ou un réseau" }, { value: "several", title: "Plusieurs" }]} value={isSet ? "several" : "one"} choose={choice => setIsSet(choice === "several")} /></div>}
      {isSet ? nameField : <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 12, alignItems: "start" }}>{nameField}<Titled title="Adresse"><CheckedField label="Adresse" value={address} set={setAddress} placeholder="192.168.1.42 ou 192.168.1.0/24" flaw={address ? flawIn(() => oneAddress(address)) : undefined} /></Titled></div>}
      {isSet && (
        <Titled title="Adresses">
          {entries.map((entry, index) => (
            <div key={entry.address} className={styles.entry}>
              <b>{entry.address}</b>
              <TextField label={`Commentaire de ${entry.address}`} placeholder="Commentaire" value={entry.comment} set={comment => edit(index, { comment })} />
              <Segments label={entry.address} choices={[{ value: "in", title: "Incluse" }, { value: "out", title: "Exclue" }]} value={entry.isExcluded ? "out" : "in"} choose={choice => edit(index, { isExcluded: choice === "out" })} />
              <IconButton icon={X} label={`Enlever ${entry.address}`} isFilled={false} onClick={() => setEntries(entries.toSpliced(index, 1))} />
            </div>
          ))}
          {/* As long as there is one on its way in, Return adds it rather than closing the window. */}
          <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) auto", gap: 8, alignItems: "start" }}>
            <CheckedField label="Nouvelle adresse" value={typed} set={setTyped} placeholder="192.168.1.42 ou 192.168.1.0/24" flaw={typed ? typedFlaw : undefined} onKeyDown={event => { if (event.key === "Enter" && typed) { event.preventDefault(); add(); } }} />
            <Button disabled={!typed || !!typedFlaw} onClick={add}>Ajouter</Button>
          </div>
        </Titled>
      )}
      <Titled title="Commentaire"><TextField label="Commentaire" value={comment} set={setComment} /></Titled>
    </Sheet>
  );
}
