import { ArrowDown, BookMarked, Box, CircleCheck, Link as LinkIcon, type LucideIcon, SquareDashed } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { Button, Segments } from "../../design/buttons.tsx";
import { Block, Empty, Explanation } from "../../design/parts.tsx";
import { useMachine } from "../../machines/context.ts";
import { diskStorages, roomiest, storagesWithin } from "../../proxmox/cluster.ts";
import { disksOf, storageOf } from "../../proxmox/configuration/disks.ts";
import { useStore } from "../../store.ts";
import type { Draft } from "../draft.ts";
import styles from "../newMachine.module.css";
import { CatalogueSheet } from "./CatalogueSheet.tsx";
import { InstallerSheet } from "./InstallerSheet.tsx";
import { nuanceOf, plainLinux, versionOf } from "./known.ts";
import { allOf, explanationOf, isStored, type Offer, offerIcon, offerOf, placeOf, readStock, shownOf, type Stock, usualOf } from "./offers.ts";
import { containerOptions, type Supplies, virtualMachineOptions } from "./starting.ts";

/** What the machine starts from. Choosing it fills in the rest of the form. */
export function SystemBlock({ draft }: { draft: Draft }) {
  const { session, known, cluster, machine } = useMachine(), { kind, node } = useStore(draft.state), [stock, setStock] = useState<Stock>(), [isOpeningRest, openRest] = useState(false), { source } = draft;
  /** Found beyond the cards: it keeps its place among them while others are tried. */
  const [found, setFound] = useState<{ container?: Offer; virtualMachine?: Offer }>({});
  /** Chosen here before everybody had answered, and by nobody since. */
  const isGuess = useRef(false), latest = useRef(stock), [round, retry] = useState(0);
  latest.current = stock;
  // What has brought files or taken some away.
  const movements = known.tasks.filter(task => task.outcome && ["download", "imgcopy", "imgdel"].includes(task.kind)).map(({ id }) => id).join();

  const begin = (offer: Offer | undefined) => {
    const storages = diskStorages(cluster, draft.machine).filter(({ name }) => !(name in (latest.current?.silences ?? {})));
    // Where its disk is already, when there is one: another system does not move it.
    const disk = disksOf(draft.file.configuration).find(({ use }) => use.is === "data"), current = disk && storageOf(disk);
    const supplies: Supplies = { storage: storages.find(({ name }) => name === current) ?? roomiest(storages), bridge: latest.current?.bridge, isInCluster: cluster.nodes.length > 1, drivers: latest.current?.drivers };
    if (draft.state.get().kind === "virtualMachine") draft.begin(offer?.source, virtualMachineOptions(offer?.system ?? plainLinux, supplies, offer?.id));
    else if (offer) draft.begin(offer.source, containerOptions(offer.system, supplies));
  };
  /** Chooses when nothing is, or when what was is gone. What was to be fetched may have arrived. */
  const settle = () => {
    const { current: stock } = latest;
    if (stock?.host !== node) return;
    const shelf = stock.shelves[draft.state.get().kind];
    if (!draft.hasBegun || isGuess.current) {
      isGuess.current = !stock.isWhole;
      return begin(usualOf(shelf));
    }
    const { source } = draft, offer = source && allOf(shelf).find(({ id }) => id === placeOf(source));
    // A virtual machine may start from nothing: once that is chosen, it stays.
    if (offer) begin(offer);
    else if (source?.is === "stored" && stock.isWhole && !Object.keys(stock.silences).length) begin(usualOf(shelf));
  };
  useEffect(() => {
    if (!node) return;
    const stop = new AbortController(), storages = [...new Set(["vztmpl", "iso"].flatMap(content => storagesWithin(cluster, node, content)))];
    void readStock(session.link, node, storages, known.offers[node]?.bridges[0]?.name, setStock, stop.signal);
    return () => stop.abort();
  }, [session, node, movements, round]);
  useEffect(settle, [stock, kind, draft]);

  const take = (offer: Offer | undefined) => {
    isGuess.current = false;
    begin(offer);
  };
  const find = (offer: Offer | undefined) => {
    if (offer) setFound({ ...found, [kind]: offer });
    take(offer);
  };
  const shelf = stock?.host === node ? stock.shelves[kind] : undefined, chosen = source && placeOf(source);
  // Eight cards make a row with the one that opens the rest, or seven when names are longer.
  const shown = shelf ? shownOf(shelf, kind === "container" ? 7 : source ? 6 : 5, [source && offerOf(source), found[kind]].filter((offer): offer is Offer => !!offer)) : [];
  return (
    <Block title="Système" actions={<Segments label="Genre de machine" choices={[{ value: "container", title: "Conteneur" }, { value: "virtualMachine", title: "Machine virtuelle" }]} value={kind} choose={kind => draft.change(kind)} />}>
      {!shelf || !stock ? <div style={{ height: 106 }} /> : kind === "container" && !shown.length && stock.obstacle ? <Empty icon={Box} text={stock.obstacle}><Button onClick={() => retry(round + 1)}>Réessayer</Button></Empty> : (
        <div role="radiogroup" aria-label="Système" className={styles.systems}>
          {kind === "virtualMachine" && !source && <SystemCard title="Sans installeur" icon={SquareDashed} isChosen choose={() => {}} />}
          {shown.map(offer => <SystemCard key={offer.id} title={offer.system.name} icon={offerIcon(offer)} version={versionOf(offer.system)} nuance={nuanceOf(offer.system, shown.map(({ system }) => system))} help={explanationOf(offer)} isChosen={offer.id === chosen} isToFetch={!isStored(offer)} choose={() => take(offer)} />)}
          <SystemCard title={kind === "container" ? "Catalogue" : "Autre installeur"} icon={kind === "container" ? BookMarked : LinkIcon} isChosen={false} choose={() => openRest(true)} />
        </div>
      )}
      {shelf && Object.entries(stock?.silences ?? {}).sort().map(([name, reason]) => <Explanation key={name}>{`${name}\u00A0: ${reason}`}</Explanation>)}
      {isOpeningRest && shelf && stock && (kind === "container"
        ? <CatalogueSheet shelf={shelf} obstacle={stock.obstacle} chosen={chosen} close={() => openRest(false)} choose={find} />
        : <InstallerSheet link={session.link} host={node} storages={storagesWithin(cluster, machine.node, "iso")} stored={shelf.stored} others={shelf.stored.filter(({ id }) => !shown.some(offer => offer.id === id))} canBeEmpty close={() => openRest(false)} choose={find} />)}
    </Block>
  );
}

/** Something to start from: its version in large figures, its name below. @param isToFetch the host does not have it yet */
const SystemCard = ({ title, icon: Icon, version, nuance, help, isChosen, isToFetch, choose }: { title: string; icon: LucideIcon; version?: string | undefined; nuance?: string | undefined; help?: string; isChosen: boolean; isToFetch?: boolean; choose: () => void }) => (
  <button type="button" role="radio" aria-checked={isChosen} aria-label={[title, version, nuance].filter(Boolean).join(" ")} title={help} className={styles.system} onClick={choose}>
    <span>{version ? <>{version}{nuance && <small>{nuance}</small>}</> : <Icon size={24} strokeWidth={1.6} aria-hidden />}</span>
    <span><b>{title}</b>{isChosen ? <CircleCheck size={15} strokeWidth={2.2} aria-hidden /> : isToFetch && <ArrowDown size={13} strokeWidth={2.2} aria-hidden />}</span>
  </button>
);
