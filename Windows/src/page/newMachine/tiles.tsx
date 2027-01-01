import { ArrowRight, Cpu, HardDrive, type LucideIcon, MemoryStick, Plus } from "lucide-react";
import type { CSSProperties, ReactNode } from "react";
import { Button } from "../design/buttons.tsx";
import { Steps } from "../design/controls.tsx";
import { amount as sayAmount } from "../design/format.ts";
import { Gauge } from "../design/Gauge.tsx";
import { useMachine } from "../machines/context.ts";
import { configurationOf } from "../machines/file.ts";
import { canHaveOwnThread, busOf, requestIn, slotForDisk, startDisk } from "../machines/hardware/drives.ts";
import hardware from "../machines/hardware/hardware.module.css";
import { guaranteedIn, pageOf, readMemory } from "../machines/hardware/memory.ts";
import { totalIn, withTotal } from "../machines/hardware/processor.ts";
import { FigureField } from "../machines/hardware/ShareEditor.tsx";
import { balance, figure, type Good, given, leftAfter, pulled, reachOf, readAmount, stepped, type Supply, supplyOf } from "../machines/hardware/share.ts";
import { diskStorages, free, type Machine, roomiest } from "../proxmox/cluster.ts";
import type { Configuration } from "../proxmox/configuration/configuration.ts";
import { disksOf, isPlanned, storageOf } from "../proxmox/configuration/disks.ts";
import { disk as diskSettings, settings, virtual } from "../proxmox/configuration/settings.ts";
import styles from "./newMachine.module.css";

/** Something to be set: what the machine takes of something, in a figure and on a strip, and what that leaves. */
const Tile = ({ icon: Icon, title, color, children }: { icon: LucideIcon; title: string; color: string; children: ReactNode }) => (
  <section className={styles.tile} style={{ "--color": color } as CSSProperties}>
    <header><Icon size={14} strokeWidth={2} aria-hidden />{title}</header>
    <div>{children}</div>
  </section>
);

type StockProps = { title: string; color: string; own: number; shown: string; /** All there is, and what the others have: sometimes more than there is. */ total: number | undefined; taken: number; least: number; most: number; read: (text: string) => number | undefined; set: (amount: number) => void; step: (direction: 1 | -1) => void; pull: (amount: number) => void };
/** All there is of something, in strokes: what this machine takes, what is left, what the others have. The edge is pulled, or moved with the arrows. */
function Stock({ title, color, own, shown, total, taken, least, most, read, set, step, pull }: StockProps) {
  const span = Math.max(total ?? 0, own), limit = Math.max(0, (total ?? 0) - taken);
  return (
    <>
      <div className={styles.figure}>
        <FigureField label={title} shown={shown} read={read} set={set} className={hardware.amount!} />
        <Steps label={title} value={own} min={least} max={most} set={wanted => step(wanted > own ? 1 : -1)} />
      </div>
      {total !== undefined && span > 0 && (
        <div className={styles.strip}>
          <Gauge color={color} height={18} reading={(stroke, count) => { const at = ((stroke + 0.5) / count) * span; return at < Math.min(own, limit) || (stroke === 0 && own > 0) ? "lit" : at < own ? "added" : at >= limit ? "taken" : "bare"; }} />
          <i style={{ left: `${(own / span) * 100}%` }} />
          <input type="range" aria-label={`${title}, part de l’hôte`} min={0} max={1000} value={Math.round((own / span) * 1000)} onChange={event => pull((Number(event.target.value) / 1000) * span)} onKeyDown={event => { const direction = { ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1 }[event.key]; if (direction) { event.preventDefault(); step(direction as 1 | -1); } }} />
        </div>
      )}
    </>
  );
}

/** Threads, or memory, of the host a new machine will have. */
function HostTile({ icon, title, color, good, own, guaranteed, change }: { icon: LucideIcon; title: string; color: string; good: Good; own: (supply: Supply) => number; guaranteed?: number | undefined; change: (amount: number, guaranteed: number | undefined) => void }) {
  const { cluster, machine } = useMachine();
  // The number being typed may be that of another machine, which keeps its share all the same.
  const supply = supplyOf(good, { ...machine, id: 0 }, cluster), amount = own(supply), portion = { amount, held: 0, guaranteed }, [least, most] = reachOf(supply, portion), left = leftAfter(supply, amount), set = (next: typeof portion) => change(next.amount, next.guaranteed);
  return (
    <Tile icon={icon} title={title} color={color}>
      <Stock title={title} color={color} own={amount} shown={figure(good, amount)} total={supply.total} taken={supply.others.reduce((sum, other) => sum + other.amount, 0)} least={least} most={most} read={text => readAmount(supply, text, amount)} set={wanted => set({ ...portion, ...given(supply, portion, wanted) })} step={direction => set({ ...portion, ...stepped(supply, portion, direction) })} pull={wanted => set({ ...portion, ...pulled(supply, portion, wanted, Math.max(supply.total ?? 0, amount)) })} />
      <footer>{left !== undefined && balance(good, left, false)}</footer>
    </Tile>
  );
}

export function ProcessorTile() {
  const { file, state, machine } = useMachine(), configuration = configurationOf(state), isVirtual = machine.kind === "virtualMachine";
  return (
    <HostTile
      icon={Cpu} title="Processeur" color="var(--processor)" good={{ is: "threads", by: isVirtual ? configuration.get(virtual.sockets) : 1 }}
      // Without a number, a container has all those of its host.
      own={({ total }) => (isVirtual ? totalIn(configuration) : (configuration.get(settings.cores) ?? total ?? 1))}
      change={amount => file.edit(configuration => (isVirtual ? withTotal(configuration, amount) : configuration.with(settings.cores, amount)))}
    />
  );
}

export function MemoryTile() {
  const { file, state, machine } = useMachine(), configuration = configurationOf(state), isVirtual = machine.kind === "virtualMachine";
  return (
    <HostTile
      icon={MemoryStick} title="Mémoire" color="var(--memory)" good={{ is: "memory", by: isVirtual ? pageOf(configuration) : 1024 ** 2 }} own={() => configuration.get(settings.memory)} guaranteed={isVirtual ? guaranteedIn(configuration) : undefined}
      change={(amount, guaranteed) => file.edit(configuration => (guaranteed === undefined ? configuration : configuration.with(virtual.minimumMemory, guaranteed)).with(settings.memory, amount))}
    />
  );
}

const gibibyte = 1024 ** 3;
/** The disk a machine starts from, while it is still to be made. @property isCopy it takes the size of the image it is a copy of */
export type MainDisk = { slot: string; storage: string; size: number; isCopy: boolean };
export function mainDiskIn(configuration: Configuration, kind: Machine["kind"]): MainDisk | undefined {
  const slot = kind === "container" ? "rootfs" : startDisk(configuration), request = slot && requestIn(configuration.get(diskSettings.volume(slot)));
  return slot && request ? { slot, ...request, isCopy: !!configuration.get(diskSettings.importedImage(slot)) } : undefined;
}
const plannedOn = (configuration: Configuration, storage: string) => disksOf(configuration).filter(disk => isPlanned(disk) && storageOf(disk) === storage);
/** Asks for a disk where there is none: one like those Proxmox suggests. */
function withMainDisk(configuration: Configuration, storage: string, kind: Machine["kind"]): Configuration {
  const slot = kind === "container" ? "rootfs" : slotForDisk(configuration);
  if (!slot) return configuration;
  const next = configuration.withOption(slot, `${storage}:${kind === "container" ? 8 : 32}`);
  return kind === "virtualMachine" && canHaveOwnThread(busOf(slot), configuration.get(virtual.diskController)) ? next.with(diskSettings.hasOwnThread(slot), true) : next;
}
/** Takes the main disk to another storage, with the small ones that were to be made next to it: the settings of UEFI, a TPM, cloud-init. */
export function withMainDiskOn(configuration: Configuration, storage: string, kind: Machine["kind"]): Configuration {
  const main = mainDiskIn(configuration, kind);
  return main ? plannedOn(configuration, main.storage).filter(({ slot, use }) => slot === main.slot || ["firmware", "trusted", "media"].includes(use.is)).reduce((next, { slot, volume }) => next.with(diskSettings.volume(slot), storage + volume.slice(main.storage.length)), configuration) : configuration;
}

/** The disk a new machine starts from: how large, and on which storage. */
export function DiskTile() {
  const { file, state, cluster, machine } = useMachine(), { kind } = machine, configuration = configurationOf(state), storages = diskStorages(cluster, machine), disk = mainDiskIn(configuration, kind), storage = disk && !disk.isCopy ? storages.find(({ name }) => name === disk.storage) : undefined, roomy = roomiest(storages)?.name;
  const frame = (children: ReactNode) => <Tile icon={HardDrive} title="Disque" color="var(--disk)">{children}</Tile>;
  if (!disk || !storage?.usage) return frame(
    <>
      <span style={{ color: "var(--secondary)" }}>{disk ? (disk.isCopy ? `De la taille de son image, sur ${disk.storage}` : `${disk.storage} ne répond pas`) : roomy ? "Aucun disque" : "Aucun stockage de cet hôte ne prend de disque"}</span>
      {roomy && !disk?.isCopy && <div><Button icon={disk ? ArrowRight : Plus} onClick={() => file.edit(configuration => (disk ? withMainDiskOn(configuration, roomy, kind) : withMainDisk(configuration, roomy, kind)))}>{`${disk ? "Mettre" : "Ajouter"} sur ${roomy}`}</Button></div>}
    </>,
  );
  // What is still to be made there besides it counts as taken.
  const promised = plannedOn(configuration, storage.name).filter(({ slot }) => slot !== disk.slot).reduce((sum, { size }) => sum + (size ?? 0), 0), total = Math.floor(storage.usage.total / gibibyte), taken = (storage.usage.used + promised) / gibibyte, left = (free(storage.usage) - promised) / gibibyte - disk.size;
  const set = (size: number) => file.set(diskSettings.volume(disk.slot), `${storage.name}:${Math.max(1, Math.round(size))}`), stepFor = (size: number) => (size < 16 ? 1 : size < 64 ? 8 : size < 256 ? 32 : 64);
  return frame(
    <>
      <Stock
        title="Disque" color="var(--disk)" own={disk.size} shown={`${disk.size}\u00A0Go`} total={total} taken={taken} least={1} most={2 ** 20} set={set}
        read={text => { const bytes = readMemory(text, disk.size * gibibyte); return bytes === undefined || bytes < gibibyte ? undefined : Math.round(bytes / gibibyte); }}
        step={direction => { const step = stepFor(direction > 0 ? disk.size : disk.size - 1); set(direction > 0 ? (Math.floor(disk.size / step) + 1) * step : Math.max(1, (Math.ceil(disk.size / step) - 1) * step)); }}
        pull={wanted => { const step = total > 2000 ? 8 : total > 300 ? 2 : 1; set(Math.max(1, Math.round(wanted / step) * step)); }}
      />
      <footer>
        {left >= 0 ? `Il restera ${sayAmount(left * gibibyte)}` : `Il manquera ${sayAmount(-left * gibibyte)}`} sur
        {storages.length > 1 ? <select aria-label="Stockage" className={styles.place} value={storage.name} onChange={event => file.edit(configuration => withMainDiskOn(configuration, event.target.value, kind))}>{storages.map(({ name, usage }) => <option key={name} value={name}>{`${name}\u2003${usage ? sayAmount(free(usage)) : ""} libres`}</option>)}</select> : <b style={{ fontWeight: 500 }}>{storage.name}</b>}
      </footer>
    </>,
  );
}
