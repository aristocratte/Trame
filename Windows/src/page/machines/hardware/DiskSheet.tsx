import { Archive, CircleDashed, Eraser, GitBranch, HardDrive, PencilOff, RefreshCw, Scissors, Waypoints, Zap } from "lucide-react";
import { Fragment, useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { Advanced, CheckedField, ChoiceCards, NumberField, Picker, Titled } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { diskStorages, free, holdsFiles, roomiest, storagesWithin } from "../../proxmox/cluster.ts";
import type { Setting } from "../../proxmox/configuration/configuration.ts";
import { diskIn, disksOf, storageOf } from "../../proxmox/configuration/disks.ts";
import { type DiskLimit, disk, virtual } from "../../proxmox/configuration/settings.ts";
import { fileName } from "../../proxmox/volumes.ts";
import { StorageCards } from "../../storages/StorageCards.tsx";
import { useMachine } from "../context.ts";
import { configurationOf } from "../file.ts";
import { SizeField, SlotChoice, VolumeChoices } from "./Choices.tsx";
import { busOf, canHaveOwnThread, gibibytes, movedInto, requestIn, scaleOf, slotForDisk } from "./drives.ts";
import styles from "./hardware.module.css";
import { Grid, PartSwitch, Toggles } from "./PartRow.tsx";
import { everythingIn, Part, plug, presenceOf } from "./part.ts";
import { CachePicture } from "./pictures.tsx";

/** A disk of a virtual machine: a new one, the options of one that is there, or one to plug back. */
export function DiskSheet({ purpose, slot, close }: { purpose: "new" | "change" | "plugBack"; slot?: string | undefined; close: () => void }) {
  const { session, cluster, file, state, machine } = useMachine(), configuration = configurationOf(state), everything = everythingIn(state), taken = purpose === "change" && slot ? everything.withOption(slot, undefined) : everything;
  const storages = diskStorages(cluster, machine), images = storagesWithin(cluster, machine.node, "import"), controller = configuration.get(virtual.diskController);
  const [part, setPart] = useState(() => {
    if (purpose === "change" && slot) return new Part(slot, configuration);
    const own = slotForDisk(taken) ?? "scsi0", empty = new Part(own);
    if (purpose === "plugBack") return empty.with(disk.volume, diskIn(configuration, slot ?? "")?.volume ?? "");
    // With the disks that are there already, or where there is the most room.
    const usual = disksOf(taken).map(storageOf).find(name => storages.some(storage => storage.name === name)) ?? roomiest(storages)?.name ?? "";
    return empty.with(disk.volume, `${usual}:32`).with(disk.hasOwnThread, canHaveOwnThread(busOf(own), controller));
  });
  /** The image a new disk starts as a copy of, empty until it is chosen. Nothing for an empty disk. */
  const [copy, setCopy] = useState(part.get(disk.importedImage) || undefined);

  const request = requestIn(part.get(disk.volume)), storage = storages.find(({ name }) => name === request?.storage), ask = (news: { storage?: string; size?: number }) => { const next = { ...request!, ...news }; setPart(part.with(disk.volume, `${next.storage}:${next.size}`)); };
  // A disk in use has to be unplugged first: a running machine could end up with it in two slots at once.
  const canChooseSlot = purpose !== "change" || presenceOf(state, slot ?? "") === "planned", options = <Options part={part} set={setPart} controller={controller} />, fine = <FineOptions part={part} set={setPart} offersFormat={!!storage && holdsFiles(storage)} />;
  return (
    <Sheet
      icon={HardDrive} title={purpose === "new" ? "Nouveau disque" : purpose === "change" ? `Options de ${slot}` : `Rebrancher ${fileName(part.get(disk.volume))}`} confirmation={{ new: "Ajouter", change: "Valider", plugBack: "Rebrancher" }[purpose]}
      isReady={copy !== "" && (!request || !!storage)} width={600} close={close} confirm={() => plug(file, part.with(disk.importedImage, copy ?? ""), purpose === "change" ? slot : undefined)}
    >
      {request && (
        <>
          {/* Something to copy, for those who have images of disks on a storage. */}
          {images.length > 0 && (
            <Titled title="Contenu">
              <div style={{ display: "flex" }}><Segments label="Contenu" choices={[{ value: "empty", title: "Vide" }, { value: "copy", title: "Copie d’une image" }]} value={copy === undefined ? "empty" : "copy"} choose={choice => { setCopy(choice === "copy" ? "" : undefined); ask({ size: choice === "copy" ? 0 : 32 }); }} /></div>
              {copy !== undefined && <VolumeChoices link={session.link} node={machine.node} storages={images} content="import" absence="Aucune image de disque sur ces stockages" value={copy} set={setCopy} />}
            </Titled>
          )}
          <Titled title="Stockage"><StorageCards storages={storages} added={copy === undefined ? request.size * 1024 ** 3 : undefined} value={request.storage} set={storage => ask({ storage })} /></Titled>
          {copy === undefined && <Titled title="Taille"><SizeField size={request.size} set={size => ask({ size })} scale={scaleOf(0, gibibytes(storage?.usage && free(storage.usage)))} storage={request.storage} /></Titled>}
        </>
      )}
      {canChooseSlot && <Titled title="Emplacement"><SlotChoice taken={taken} slot={part.slot} set={slot => setPart(movedInto(part, slot))} /></Titled>}
      {/* First of all a new disk has a size and a place. Its options are good as they are. */}
      {purpose === "change" ? <>{options}<Advanced>{fine}</Advanced></> : <Advanced>{options}{fine}</Advanced>}
    </Sheet>
  );
}

/** How the server's memory stands between a virtual machine and its disk. */
const caches = [
  { value: "none", title: "Sans cache", help: "Le serveur ne garde rien en mémoire. Seul le cache du disque lui-même sert.", picture: <CachePicture inMemory={0} onDisk={0.8} /> },
  { value: "directsync", title: "Synchrone", help: "Rien en mémoire, et chaque écriture attend d’être sur le disque.", picture: <CachePicture inMemory={0} onDisk={1} /> },
  { value: "writethrough", title: "En lecture", help: "La mémoire du serveur accélère les lectures. Chaque écriture attend d’être sur le disque.", picture: <CachePicture inMemory={0.5} onDisk={1} /> },
  { value: "writeback", title: "En écriture", help: "La mémoire du serveur accélère les lectures et les écritures. Une coupure de courant perd les dernières.", picture: <CachePicture inMemory={1} onDisk={0.5} /> },
  { value: "unsafe", title: "Sans garantie", help: "Comme «\u00A0En écriture\u00A0», sans jamais attendre le disque, même quand la machine le demande.", picture: <CachePicture inMemory={1} onDisk={0.15} isRisky /> },
];

type PartProps = { part: Part; set: (part: Part) => void };

/** What people set on the disk of a virtual machine. */
function Options({ part, set, controller }: PartProps & { controller: string }) {
  const bus = busOf(part.slot), hasThread = canHaveOwnThread(bus, controller), canBeReadOnly = bus === "scsi" || bus === "virtio", own = { part, set };
  return (
    <>
      <Titled title="Cache"><ChoiceCards label="Cache" cards={caches.map(card => ({ ...card, detail: card.value }))} value={part.get(disk.cache)} set={cache => set(part.with(disk.cache, cache))} /></Titled>
      <Toggles>
        <PartSwitch {...own} setting={disk.discards} icon={Scissors} title="Rendre l’espace libéré" help={"Discard, ou TRIM\u00A0: ce que la machine efface redevient libre sur le stockage."} />
        <PartSwitch {...own} setting={disk.looksLikeSSD} icon={Zap} title="Émuler un SSD" isOff={bus === "virtio"} help={bus === "virtio" ? "Pas sur le bus VirtIO" : "SSD emulation\u00A0: le système voit un SSD plutôt qu’un disque à plateaux."} />
        <PartSwitch {...own} setting={disk.hasOwnThread} icon={GitBranch} title="Thread dédié" isOff={!hasThread} help={hasThread ? "IO thread\u00A0: le disque a son propre thread sur le serveur." : "Sur le bus VirtIO, ou SCSI avec le contrôleur VirtIO SCSI single"} />
        <PartSwitch {...own} setting={disk.isReadOnly} icon={PencilOff} title="Lecture seule" isOff={!canBeReadOnly} help={canBeReadOnly ? "" : "Sur les bus SCSI et VirtIO"} />
        <PartSwitch {...own} setting={disk.isBackedUp} icon={Archive} title="Dans les sauvegardes" />
        <PartSwitch {...own} setting={disk.isReplicated} icon={RefreshCw} title="Dans la réplication" />
      </Toggles>
    </>
  );
}

const nameFlaw = (most: number) => (text: string) => (!/^[\w -]*$/.test(text) ? "Des lettres sans accent, des chiffres, - et _" : text.length > most ? `${most} caractères au plus` : undefined);
/** Twenty bytes: a letter with an accent takes two. */
const serialFlaw = (text: string) => (new TextEncoder().encode(text).length > 20 ? "Vingt caractères au plus" : undefined);
const wwnFlaw = (text: string) => (!text || /^0x[\da-f]{16}$/i.test(text) ? undefined : "0x, puis seize chiffres et lettres de a à f");

/** The rest of what Proxmox lets one set on such a disk. @param offersFormat a disk about to be made in a folder can be of several formats */
function FineOptions({ part, set, offersFormat }: PartProps & { offersFormat: boolean }) {
  const bus = busOf(part.slot), own = { part, set };
  const picker = (title: string, setting: (slot: string) => Setting<string>, choices: [value: string, title: string][]) => <Titled title={title}><Picker label={title} value={part.get(setting)} set={value => set(part.with(setting, value))} choices={choices.map(([value, title]) => ({ value, title }))} width="100%" /></Titled>;
  const field = (title: string, setting: (slot: string) => Setting<string>, placeholder: string, flaw: (text: string) => string | undefined) => <Titled title={title}><CheckedField label={title} value={part.get(setting)} set={text => set(part.with(setting, text))} placeholder={placeholder} flaw={flaw(part.get(setting))} /></Titled>;
  return (
    <>
      <Titled title="Limites"><Limits {...own} /></Titled>
      <Grid>
        {picker("Entrées-sorties asynchrones", disk.asynchronousIO, [["", "Selon le stockage"], ["io_uring", "io_uring"], ["native", "native"], ["threads", "threads"]])}
        {offersFormat && picker("Format", disk.format, [["", "Celui du stockage"], ["raw", "raw"], ["qcow2", "qcow2"], ["vmdk", "vmdk"]])}
        {field("Numéro de série", disk.serial, "Aucun", serialFlaw)}
        {bus !== "virtio" && field("Nom mondial (WWN)", disk.worldWideName, "Aucun", wwnFlaw)}
        {bus === "scsi" && field("Fabricant", disk.vendor, "QEMU", nameFlaw(8))}
        {bus === "scsi" && field("Modèle", disk.product, "QEMU HARDDISK", nameFlaw(16))}
        {picker("Si une écriture échoue", disk.writeError, [["", "Pause si plus de place"], ["stop", "Toujours en pause"], ["report", "Prévenir le système"], ["ignore", "Ignorer"]])}
        {picker("Si une lecture échoue", disk.readError, [["", "Prévenir le système"], ["stop", "Mettre en pause"], ["ignore", "Ignorer"]])}
      </Grid>
      <Toggles>
        <PartSwitch {...own} setting={disk.detectsZeroes} icon={CircleDashed} title="Repérer les zéros" help={"Detect zeroes\u00A0: écrire des zéros ne prend pas de place sur le stockage."} />
        <PartSwitch {...own} setting={disk.forgetsWrites} icon={Eraser} title="Oublier à l’arrêt" help={"Snapshot mode\u00A0: ce qui est écrit sur ce disque est perdu quand la machine s’éteint."} />
        <PartSwitch {...own} setting={disk.isShared} icon={Waypoints} title="Sur tous les nœuds" help={"Shared\u00A0: pour un volume déjà partagé par ailleurs. Proxmox ne le partage pas lui-même."} />
      </Toggles>
    </>
  );
}

const limits: { title: string; names: [DiskLimit, DiskLimit, DiskLimit, DiskLimit] }[] = [{ title: "Lecture", names: ["mbps_rd", "mbps_rd_max", "iops_rd", "iops_rd_max"] }, { title: "Écriture", names: ["mbps_wr", "mbps_wr_max", "iops_wr", "iops_wr_max"] }];
const headings = ["Débit", "En pointe", "Opérations", "En pointe"];

/** What a disk is held to, reading and writing. Empty: as fast as it goes. */
const Limits = ({ part, set }: PartProps) => (
  <div className={styles.limits}>
    <span />
    {headings.map((heading, index) => <span key={index}>{heading}</span>)}
    {limits.map(({ title, names }) => (
      <Fragment key={title}>
        <b>{title}</b>
        {names.map((name, index) => <NumberField key={name} label={`${title}, ${headings[index]!.toLowerCase()}`} value={part.get(slot => disk.limit(slot, name))} set={value => set(part.with(slot => disk.limit(slot, name), value))} isWhole={name.startsWith("iops")} unit={name.startsWith("iops") ? "op/s" : "Mo/s"} placeholder="Illimité" width="100%" />)}
      </Fragment>
    ))}
  </div>
);
