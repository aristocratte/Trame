import { Archive, ArrowUp, BookMarked, HardDrive, Inbox, Link as LinkIcon, Pause, Settings2, Trash2, X } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { Button, Segments } from "../design/buttons.tsx";
import { IconButton } from "../design/controls.tsx";
import { amount, amountOf, percent, precise } from "../design/format.ts";
import { Gauge } from "../design/Gauge.tsx";
import { Anchored, MoreMenu, NativeMenu, type Question, QuestionPopover } from "../design/overlays.tsx";
import { Block, Empty, Explanation, IconTile, ListRow, PageHeader } from "../design/parts.tsx";
import { BackupRow } from "../machines/backups/BackupRow.tsx";
import { RestoreSheet } from "../machines/backups/RestoreSheet.tsx";
import { MachineContext, useMachineOf } from "../machines/context.ts";
import { type Reading, reading, valueOf } from "../machines/file.ts";
import { RefusalNotice } from "../machines/marks.tsx";
import { CatalogueSheet } from "../newMachine/systems/CatalogueSheet.tsx";
import { InstallerSheet } from "../newMachine/systems/InstallerSheet.tsx";
import { type Offer, type Stock, stockOf } from "../newMachine/systems/offers.ts";
import { deleteVolume, endOf, volumesOn } from "../proxmox/calls.ts";
import { type Cluster, free, type Machine, share, type Storage } from "../proxmox/cluster.ts";
import { changeStorage, type Definition, readingDefinitions, readingTemplates, removeStorage } from "../proxmox/storages.ts";
import { fileName, type Volume } from "../proxmox/volumes.ts";
import { attempt, Unread } from "../servers/link.ts";
import { explain } from "../servers/refusal.ts";
import type { Known, Session } from "../servers/session.ts";
import { Page } from "../shell/Page.tsx";
import type { Subject } from "../shell/place.ts";
import { useStore } from "../store.ts";
import { machineIcon } from "../words/machines.ts";
import { familiesOf, familyOf } from "./families.ts";
import { PruneSheet } from "./PruneSheet.tsx";
import { StorageSheet } from "./StorageSheet.tsx";
import { storageTitle } from "../words/storages.ts";
import styles from "./storages.module.css";

type Opened = { is: "installer" | "prune" } | { is: "catalogue"; stock: Stock } | { is: "restore"; backup: Volume; machine: Machine } | { is: "settings"; definition: Definition };

/** A storage and everything on it. */
export function StoragePage({ session, known, cluster, storage, open }: { session: Session; known: Known; cluster: Cluster; storage: Storage; open: (subject: Subject) => void }) {
  const { link, workshop, uploads } = session, [volumes, setVolumes] = useState<Reading<Volume[]>>(), [chosen, choose] = useState<string>(), [sheet, setSheet] = useState<Opened>(), [refusal, setRefusal] = useState<string>(), [question, ask] = useState<Question>(), files = useRef<HTMLInputElement>(null);
  const sending = useStore(uploads.all).filter(upload => upload.storage === storage.id), { usage, accepts, name, node } = storage, all = valueOf(volumes) ?? [], families = familiesOf(storage, all), family = families.find(({ id }) => id === chosen) ?? families.find(({ id }) => all.some(({ content }) => familyOf(content).id === id)) ?? families[0], shown = all.filter(({ content }) => familyOf(content).id === family?.id).toSorted((a, b) => (b.createdAt ?? 0) - (a.createdAt ?? 0) || (a.id < b.id ? -1 : 1));
  const load = async () => setVolumes(await reading(() => volumesOn(link, storage)));
  // What has brought something here or taken it away.
  const movements = known.tasks.filter(task => task.outcome && ["download", "imgcopy", "imgdel", "vzdump", "prunebackups"].includes(task.kind)).map(({ id }) => id).join();
  useEffect(() => void load(), [storage.id, movements]);
  const told = async (work: () => Promise<unknown>) => {
    const answer = await attempt(work);
    setRefusal("refusal" in answer ? explain(answer.refusal) : undefined);
    await session.refresh();
    return "value" in answer;
  };
  const definition = async () => {
    const found = (await readingDefinitions(link)).find(({ id }) => id === name);
    if (!found) throw new Unread({ kind: "rejected", message: "Ce stockage n’est plus sur le serveur." });
    return found;
  };
  /** What is chosen comes to this storage. What is there already stays as it is. */
  const fetch = (offer: Offer | undefined) => offer?.source.is === "download" && void told(async () => {
    const { download } = offer.source as Extract<Offer["source"], { is: "download" }>, task = await workshop.fetching(download, storage), failure = task && (await endOf(link, task));
    if (failure) throw new Unread({ kind: "rejected", message: failure });
  });
  const leave = async (work: () => Promise<unknown>) => { if (await told(work)) open({ is: "server" }); };
  const tenants = new Set(all.filter(({ content, machine }) => familyOf(content).id === "disks" && cluster.machines.some(({ id }) => id === machine)).map(({ machine }) => machine)).size, takesFiles = ["iso", "vztmpl", "import"].some(content => accepts.includes(content));
  const askToLeave = () => ask({ text: `Retirer ${name}\u00A0?`, consequence: tenants ? `${tenants} ${tenants === 1 ? "machine a ses disques ici et ne démarrera" : "machines ont leurs disques ici et ne démarreront"} plus tant qu’il n’est pas remis. Rien de ce qui est dessus n’est effacé.` : "Proxmox l’oublie. Rien de ce qui est dessus n’est effacé.", confirmation: "Retirer", perform: () => void leave(() => removeStorage(link, name)) });
  return (
    <Page
      part={storage.id}
      header={
        <PageHeader tile={<IconTile icon={HardDrive} side={42} />} title={storageTitle(storage, cluster)} state={usage ? undefined : { text: "Absent", tint: "var(--muted)" }} facts={usage ? [`${amountOf(usage.used, usage.total)} utilisés`, `${amount(free(usage))} libres`] : []}>
          <Anchored>
            {(anchor, hook) => (
              <>
                {takesFiles && <><Button weight="primary" icon={ArrowUp} popoverTarget="add-file" style={{ anchorName: "--add-file" } as React.CSSProperties}>Ajouter</Button><NativeMenu id="add-file" anchor="--add-file" families={[[
                  ...(accepts.includes("iso") ? [{ title: "Installeur depuis une adresse…", icon: LinkIcon, choose: () => setSheet({ is: "installer" }) }] : []),
                  ...(accepts.includes("vztmpl") ? [{ title: "Modèle du catalogue…", icon: BookMarked, choose: () => void told(async () => { const templates = await readingTemplates(link, node); setSheet({ is: "catalogue", stock: stockOf(node, { files: all, catalogue: { value: templates }, storages: [storage] }) }); }) }] : []),
                  { title: "Fichier de cet ordinateur…", icon: ArrowUp, choose: () => files.current?.click() },
                ]]} /></>}
                <Button icon={Settings2} onClick={() => void told(async () => setSheet({ is: "settings", definition: await definition() }))}>Réglages</Button>
                <span style={hook}><MoreMenu label="Autres actions" families={[
                  [...(accepts.includes("backup") ? [{ title: "Faire le ménage dans les sauvegardes…", icon: Archive, choose: () => setSheet({ is: "prune" }) }] : []), { title: "Suspendre", icon: Pause, help: "Proxmox ne s’en sert plus tant qu’il n’est pas repris", choose: () => void leave(async () => { const known = await definition(); await changeStorage(link, known, { ...known, isOn: false }); }) }],
                  [{ title: "Retirer…", icon: Trash2, isDangerous: true, choose: askToLeave }],
                ]} /></span>
                <QuestionPopover anchor={anchor} question={question} close={() => ask(undefined)} />
              </>
            )}
          </Anchored>
          <input ref={files} type="file" multiple hidden accept=".iso,.img,.gz,.xz,.zst,.ova,.qcow2,.raw,.vmdk" onChange={event => { for (const file of event.target.files ?? []) void uploads.send(file, storage); event.target.value = ""; }} />
        </PageHeader>
      }
    >
      {refusal && <RefusalNotice dismiss={() => setRefusal(undefined)}>{refusal}</RefusalNotice>}
      {usage && <Block title="Occupation" count={percent(share(usage))}><Gauge reading={share(usage)} color="var(--disk)" height={22} /></Block>}
      {sending.length > 0 && (
        <Block title="Envois">
          <div>
            {sending.map(({ id, name, size, share, failure }) => (
              <div key={id}>
                <ListRow icon={ArrowUp} title={name} detail={amountOf(size * share, size)}>
                  <div className={styles.sending}><div><Gauge reading={share} color="var(--accent)" height={12} /></div><span>{percent(share)}</span></div>
                  <IconButton icon={X} label={failure ? "Retirer" : "Arrêter l’envoi"} isFilled={false} onClick={() => uploads.stop(id)} />
                </ListRow>
                {failure && <Explanation>{failure}</Explanation>}
              </div>
            ))}
          </div>
        </Block>
      )}
      {volumes && "failure" in volumes ? <Explanation>{volumes.failure}</Explanation> : volumes && (
        <Block title={family?.title ?? "Contenu"} count={shown.length ? `${shown.length}, soit ${amount(shown.reduce((sum, { size }) => sum + size, 0))}` : undefined} actions={families.length > 1 && family && <Segments label="Contenu" choices={families.map(({ id, title }) => ({ value: id, title }))} value={family.id} choose={choose} />}>
          {shown.length ? <div>{shown.map(volume => {
            const machine = cluster.machines.find(({ id }) => id === volume.machine), own = { session, volume, storage, reload: load };
            if (volume.content !== "backup") return <VolumeRow key={volume.id} {...own} machine={familyOf(volume.content).id === "disks" ? machine : undefined} open={open} />;
            // A machine that is gone comes back under its own number, unless another one has taken it since.
            const recipe = machine ? undefined : workshop.recipeFor(volume, storage), restore = machine ? () => setSheet({ is: "restore", backup: volume, machine }) : recipe && (() => workshop.make(recipe, { is: "place", subject: { is: "storage", id: storage.id } }));
            return <BackupRow key={volume.id} {...own} machineName={machine?.name} owner={machine?.name ?? (volume.machine ? `Machine ${volume.machine}, supprimée` : fileName(volume.id))} restore={restore} />;
          })}</div> : <Empty icon={family?.icon ?? Inbox} text="Rien pour l’instant" />}
        </Block>
      )}
      {sheet?.is === "installer" && <InstallerSheet link={link} host={node} storages={[storage]} stored={[]} close={() => setSheet(undefined)} choose={fetch} />}
      {sheet?.is === "catalogue" && <CatalogueSheet shelf={sheet.stock.shelves.container} obstacle={sheet.stock.obstacle} close={() => setSheet(undefined)} choose={fetch} />}
      {sheet?.is === "prune" && <PruneSheet session={session} cluster={cluster} storage={storage} close={() => setSheet(undefined)} done={setRefusal} />}
      {sheet?.is === "settings" && <StorageSheet session={session} cluster={cluster} known={sheet.definition} close={() => setSheet(undefined)} />}
      {sheet?.is === "restore" && <Restoring session={session} cluster={cluster} machine={sheet.machine} backup={sheet.backup} storage={storage} open={open} close={() => setSheet(undefined)} />}
    </Page>
  );
}

/** As on the page of the machine it is about. */
function Restoring({ session, cluster, machine, backup, storage, open, close }: { session: Session; cluster: Cluster; machine: Machine; backup: Volume; storage: Storage; open: (subject: Subject) => void; close: () => void }) {
  const target = useMachineOf(session, cluster, machine, open);
  useEffect(() => void target.file.load(session.link, machine, [storage]), []);
  return valueOf(target.state.setup) && <MachineContext value={target}><RestoreSheet backup={{ volume: backup, storage }} close={close} /></MachineContext>;
}

/** Anything on a storage but a backup, and what can be done with it. @param machine whose disk it is */
function VolumeRow({ session, volume, storage, machine, reload, open }: { session: Session; volume: Volume; storage: Storage; machine: Machine | undefined; reload: () => Promise<void>; open: (subject: Subject) => void }) {
  const { id, content, size, createdAt, isProtected } = volume, { title, icon, id: family } = familyOf(content), [question, ask] = useState<Question>(), [isLeaving, setLeaving] = useState(false), [failure, setFailure] = useState<string>();
  const remove = async () => {
    setLeaving(true);
    setFailure(await session.run(() => deleteVolume(session.link, storage, id)));
    await reload();
    setLeaving(false);
  };
  return (
    <>
      <ListRow icon={icon} title={fileName(id).replace(/^.*:/, "")} detail={[amount(size), createdAt && precise(createdAt), family === "disks" && !machine && "Plus aucune machine ne s’en sert"].filter(Boolean).join("\u2003")}>
        {machine && <Button weight="quiet" icon={machineIcon(machine)} onClick={() => open({ is: "machine", id: machine.id, tab: "hardware" })}>{machine.name}</Button>}
        {(content === "iso" || content === "vztmpl") && <Button onClick={() => session.workshop.prepare(volume, storage.node)}>Créer une machine</Button>}
        {/* A disk goes with its machine, unless the machine is gone. */}
        {!machine && <Anchored>{(anchor, hook) => (
          <>
            <span style={hook}><IconButton icon={Trash2} label={isProtected ? "Protégé dans Proxmox" : `Supprimer (${title.toLowerCase()})`} isFilled={false} disabled={isProtected || isLeaving} onClick={() => ask({ text: `Supprimer ${fileName(id).replace(/^.*:/, "")}\u00A0?`, consequence: `${amount(size)} effacés pour de bon.`, confirmation: "Supprimer", perform: () => void remove() })} /></span>
            <QuestionPopover anchor={anchor} question={question} close={() => ask(undefined)} />
          </>
        )}</Anchored>}
      </ListRow>
      {failure && <Explanation>{failure}</Explanation>}
    </>
  );
}
