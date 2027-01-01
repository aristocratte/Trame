import { ArrowLeftRight, Cable, Disc, HardDrive, type LucideIcon, PlugZap, RotateCw, Zap } from "lucide-react";
import { useEffect, useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { AnswerRow, ChoiceCards, Picker, Titled } from "../../design/controls.tsx";
import { amount } from "../../design/format.ts";
import { Gauge } from "../../design/Gauge.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { IconTile } from "../../design/parts.tsx";
import { type Cluster, diskStorages, free, loadOf, type Machine, type Node, roomiest, share, type Storage } from "../../proxmox/cluster.ts";
import { carriedVolumes, type Disk, sizeOfAll, storageOf, storagesOf } from "../../proxmox/configuration/disks.ts";
import { type Outlook, readingOutlook } from "../../proxmox/outlook.ts";
import { fileName } from "../../proxmox/volumes.ts";
import { attempt } from "../../servers/link.ts";
import { withDe } from "../../words/french.ts";
import { useMachine } from "../context.ts";
import { configurationOf } from "../file.ts";
import type { Job } from "../jobs.ts";
import styles from "./commands.module.css";

/** A machine about to go to another host: where it can go, what holds it back, and where its disks go. */
export class MigrationPlan {
  readonly nodes: Node[];
  /** Of the disks that the other hosts cannot reach where they are. */
  readonly localDisks: Disk[];
  /** While it runs, Proxmox copies the disks of a virtual machine to whatever storage it is given. Otherwise each arrives on the storage of the same name. */
  readonly canChooseStorages: boolean;
  readonly #machine: Machine;
  readonly #cluster: Cluster;
  readonly #disks: Disk[];
  readonly #outlook: Outlook | undefined;
  readonly #moves: Record<string, string>;

  /** @param moves the storages chosen over there, by those the disks are on here */
  constructor(machine: Machine, cluster: Cluster, disks: Disk[], outlook: Outlook | undefined, moves: Record<string, string>) {
    [this.#machine, this.#cluster, this.#disks, this.#outlook, this.#moves] = [machine, cluster, disks, outlook, moves];
    const shared = new Set(cluster.storages.filter(({ isShared }) => isShared).map(({ name }) => name));
    this.nodes = cluster.nodes.filter(({ id }) => id !== machine.node);
    this.localDisks = disks.filter(disk => !shared.has(storageOf(disk) ?? ""));
    this.canChooseStorages = machine.kind === "virtualMachine" && !!loadOf(machine);
  }

  get localStorages(): string[] {
    return storagesOf(this.localDisks);
  }

  /** What a host lacks to take the machine in. */
  missingOn(node: string): string[] {
    const told = this.#outlook?.missing[node] ?? [], here = this.localStorages;
    if (this.canChooseStorages) return !this.placesOn(node).length && here.length ? here : told.filter(name => !here.includes(name));
    const there = new Set(this.#cluster.storages.filter(storage => storage.isShared || storage.node === node).map(({ name }) => name));
    return [...new Set([...told, ...storagesOf(this.#disks).filter(name => !there.has(name))])].sort();
  }

  placesOn(node: string): Storage[] {
    return diskStorages(this.#cluster, { node, kind: this.#machine.kind });
  }

  /** Where the disks of a storage go: as chosen, on the one of the same name, or where there is the most room. */
  placeOf(storage: string, node: string): string | undefined {
    const places = this.placesOn(node);
    return [this.#moves[storage], storage].find(name => places.some(place => place.name === name)) ?? roomiest(places)?.name;
  }

  /** The host chosen as long as it can take the machine in, the first that can otherwise. */
  destinationFor(chosen: string | undefined): string | undefined {
    const possible = this.nodes.filter(({ id, load }) => load && !this.missingOn(id).length).map(({ id }) => id);
    return possible.find(id => id === chosen) ?? possible[0];
  }

  /** Nothing as long as Proxmox would say no. */
  jobTo(node: string | undefined): Job | undefined {
    if (!node || this.#outlook?.devices.length || this.#outlook?.disc) return undefined;
    const places = this.localStorages.map(storage => [storage, this.canChooseStorages ? (this.placeOf(storage, node) ?? storage) : storage]);
    return { is: "migrate", node, whileRunning: !!loadOf(this.#machine), ...(places.length ? { localDisks: Object.fromEntries(places) } : {}) };
  }
}

export function MigrateSheet({ close }: { close: () => void }) {
  const { session, cluster, machine, state, open } = useMachine(), [outlook, setOutlook] = useState<Outlook>(), [chosen, setChosen] = useState<string>(), [moves, setMoves] = useState<Record<string, string>>({});
  // Without an answer, what is known from here still holds.
  useEffect(() => void attempt(() => readingOutlook(session.link, machine)).then(answer => "value" in answer && setOutlook(answer.value)), [session, machine.id]);
  const plan = new MigrationPlan(machine, cluster, carriedVolumes(configurationOf(state)), outlook, moves), destination = plan.destinationFor(chosen), job = plan.jobTo(destination), size = sizeOfAll(plan.localDisks);

  const obstacle = (icon: LucideIcon, title: string) => (
    <AnswerRow key={title} icon={icon} tint="var(--warning)" title={title}>
      <Button onClick={() => { close(); open({ is: "machine", id: machine.id, tab: "hardware" }); }}>Voir le matériel</Button>
    </AnswerRow>
  );
  return (
    <Sheet icon={ArrowLeftRight} title={`Migrer ${machine.name}`} confirmation="Migrer" isReady={!!job} close={close} confirm={() => void (job && session.launch(job, machine))}>
      <Titled title="Vers">
        <ChoiceCards
          label="Vers" narrowest={160} value={destination} set={setChosen}
          cards={plan.nodes.map(({ id, load }) => {
            const missing = plan.missingOn(id);
            return {
              value: id, title: id, isOff: !load || missing.length > 0, detail: !load ? "Hors ligne" : missing.length ? `Sans ${missing.join(", ")}` : `${amount(free(load.memory))} de mémoire`,
              picture: load ? <div className={styles.load}><Gauge reading={load.processor} color="var(--processor)" height={12} /><Gauge reading={share(load.memory)} color="var(--memory)" height={12} /></div> : <PlugZap size={20} strokeWidth={1.7} />,
            };
          })}
        />
      </Titled>
      <div>
        {destination && plan.canChooseStorages && plan.localStorages.map(storage => (
          <AnswerRow key={storage} icon={HardDrive} title={`Disques ${withDe(storage)}`}>
            <Picker label={`Disques ${withDe(storage)}`} value={plan.placeOf(storage, destination) ?? ""} choices={plan.placesOn(destination).map(({ name }) => ({ value: name, title: name }))} set={place => setMoves({ ...moves, [storage]: place })} />
          </AnswerRow>
        ))}
        {outlook?.devices.map(device => obstacle(Cable, `${device} est branché sur ${machine.node}`))}
        {outlook?.disc && obstacle(Disc, `${fileName(outlook.disc)} n’est que sur ${machine.node}`)}
        {loadOf(machine) && (machine.kind === "container" ? <Said icon={RotateCw} text="Elle s’éteint, puis redémarre à l’arrivée" /> : <Said icon={Zap} text="Elle reste allumée pendant le trajet" />)}
        {size > 0 && <Said icon={HardDrive} text={`${amount(size)} à copier d’un serveur à l’autre`} />}
      </div>
    </Sheet>
  );
}

const Said = ({ icon, text }: { icon: LucideIcon; text: string }) => <div className={styles.fact}><IconTile icon={icon} side={30} />{text}</div>;
