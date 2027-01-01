import { Search } from "lucide-react";
import { type CSSProperties, type KeyboardEvent, useEffect, useRef, useState } from "react";
import { matching } from "../design/search.ts";
import { configurationOf, valueOf } from "../machines/file.ts";
import type { Cluster } from "../proxmox/cluster.ts";
import type { Known, Session } from "../servers/session.ts";
import type { Subject } from "../shell/place.ts";
import { Store, useStore } from "../store.ts";
import { commandItems, type Item, machineItems, newMachineItem, refusedItems, sectionItems, serverItems, settingItems, settingsItem, storageItems, tabItems, type Target, usualItems } from "./items.ts";
import styles from "./palette.module.css";

export const isSearching = new Store(false);

type Props = { session: Session; known: Known; cluster: Cluster; subject: Subject; open: (subject: Subject) => void };

/** Opens with Ctrl K from anywhere, except where the machine on the other side wants it. */
export function PaletteKey() {
  useEffect(() => {
    const press = (event: globalThis.KeyboardEvent) => {
      if (event.key.toLowerCase() !== "k" || !(event.ctrlKey || event.metaKey) || event.altKey || event.shiftKey || document.querySelector("dialog[open]")) return;
      event.preventDefault();
      isSearching.set(true);
    };
    window.addEventListener("keydown", press);
    return () => window.removeEventListener("keydown", press);
  }, []);
  return null;
}

/** Everything there is to go to, to do and to set, found by typing. The keyboard is enough. */
export function Palette(props: Props) {
  return useStore(isSearching) && <Panel {...props} />;
}

function Panel({ session, known, cluster, subject, open }: Props) {
  const dialog = useRef<HTMLDialogElement>(null), results = useRef<HTMLDivElement>(null), [query, setQuery] = useState(""), [selected, select] = useState<string>(), close = () => isSearching.set(false);
  useEffect(() => dialog.current?.showModal(), []);
  const machine = subject.is === "machine" ? cluster.machines.find(({ id }) => id === subject.id) : undefined, running = machine && known.jobs[machine.id], state = useStore((machine ? session.file(machine.id) : session.workshop.state.get().draft.file).state);
  const target: Target | undefined = machine && { situation: { machine, job: running && !running.failure ? running.job : undefined, hasOtherNode: cluster.nodes.length > 1 }, configuration: valueOf(state.setup) && configurationOf(state), open };

  const isTyped = !!query.trim(), machines = machineItems(known, cluster, open), others = machines.filter(({ id }) => id !== `machine ${machine?.id}`), create = newMachineItem(open);
  // Before anything is typed.
  const suggestions: { title: string; items: Item[] }[] = (machine && target ? [{ title: machine.name, items: usualItems(target) }, { title: "Machines", items: [...others, create] }] : [{ title: "Machines", items: [...machines, create] }, { title: "Stockages", items: storageItems(cluster, open) }, { title: "Serveur", items: sectionItems(session, open, false) }]).filter(({ items }) => items.length);
  // In the order in which equal matches are shown.
  const everything = isTyped ? [...machines, create, ...(target ? [...commandItems(target), ...tabItems(target), ...settingItems(target)] : []), ...storageItems(cluster, open), ...serverItems(session, known, cluster, open), settingsItem()] : [];
  const found = matching(everything, query, ({ text }) => text).slice(0, 60);
  // « mig » is enough to know what is meant, « m » is not.
  const refused = target && query.trim().length > 2 ? matching(refusedItems(target), query, ({ text }) => text).filter(({ match }) => !match.missing && ["wholeTitle", "wholeOtherName", "startOfTitle", "startOfWord"].includes(match.closeness)) : [];
  const rows = isTyped ? found.map(({ item }) => item) : suggestions.flatMap(({ items }) => items), current = rows.find(({ id }) => id === selected) ?? rows[0];

  useEffect(() => void results.current?.querySelector('[aria-selected="true"]')?.scrollIntoView({ block: "nearest" }), [current?.id]);
  const choose = (item: Item) => {
    close();
    item.choose();
  };
  const press = (event: KeyboardEvent) => {
    const step = { ArrowDown: 1, ArrowUp: -1 }[event.key];
    if (step && current) {
      event.preventDefault();
      select(rows[(rows.indexOf(current) + step + rows.length) % rows.length]?.id);
    } else if (event.key === "Enter" && current) {
      event.preventDefault();
      choose(current);
    }
  };
  const row = (item: Item, name?: string) => <Row key={item.id} item={item} name={name} isSelected={item === current} point={() => select(item.id)} choose={() => choose(item)} />;
  return (
    <dialog ref={dialog} aria-label="Rechercher" className={styles.palette} onCancel={event => (event.preventDefault(), close())} onClick={event => event.target === dialog.current && close()} onKeyDown={press}>
      <div className={styles.field}>
        <Search size={18} strokeWidth={2} aria-hidden />
        <input aria-label="Rechercher" placeholder="Machine, réglage ou commande" value={query} spellCheck={false} autoComplete="off" autoFocus onChange={event => { setQuery(event.target.value); select(undefined); }} />
      </div>
      <div ref={results} className={styles.results} role="listbox">
        {isTyped ? (
          <>
            {found.map(({ item, match }) => row(item, match.closeness === "name" ? item.text.name : undefined))}
            {/* Commands that cannot go through now are only shown to whoever asks for them, with the reason. */}
            {refused.map(({ item }) => <Row key={`refused ${item.id}`} item={item} isSelected={false} isOff />)}
            {!found.length && !refused.length && <p>Aucun résultat</p>}
          </>
        ) : suggestions.map(({ title, items }) => <div key={title}><h3>{title}</h3>{items.map(item => row(item))}</div>)}
      </div>
    </dialog>
  );
}

/** What it is, and what is worth knowing about it. @param name what Proxmox calls it, when that is what was typed */
const Row = ({ item: { title, icon: Icon, tint, detail }, name, isSelected, isOff, point, choose }: { item: Item; name?: string | undefined; isSelected: boolean; isOff?: boolean; point?: () => void; choose?: () => void }) => (
  // Rows also move under a pointer that rests: only one that moves chooses.
  <button type="button" role="option" tabIndex={-1} aria-selected={isSelected} disabled={isOff} className={styles.row} style={(tint ? { "--tint": tint } : {}) as CSSProperties} onPointerMove={event => (event.movementX || event.movementY) && point?.()} onClick={choose}>
    <Icon size={16} strokeWidth={1.9} aria-hidden />
    <b>{title}</b>
    {name && <code>{name}</code>}
    {detail && <span>{detail}</span>}
  </button>
);
