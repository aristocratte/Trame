import { ArrowRight, Camera, Clock, CopyPlus, Link2, type LucideIcon } from "lucide-react";
import { useEffect, useState } from "react";
import { Advanced, CheckedField, ChoiceCards, Picker, Titled } from "../../design/controls.tsx";
import { precise } from "../../design/format.ts";
import { Sheet } from "../../design/overlays.tsx";
import { nextNumber } from "../../proxmox/calls.ts";
import { diskStorages, holdsFiles, loadOf } from "../../proxmox/cluster.ts";
import { type DiskFormat, disksOf, ownDisks, sizeOfAll, storageOf, storagesOf } from "../../proxmox/configuration/disks.ts";
import { attempt } from "../../servers/link.ts";
import { CopyPlace } from "../../storages/StorageCards.tsx";
import { standing } from "../../words/machines.ts";
import { obstaclesTo } from "../commands.ts";
import { useMachine } from "../context.ts";
import { configurationOf, valueOf } from "../file.ts";
import { Obstacles } from "../MachineHeader.tsx";
import { copyName, nameFlaw, numberFlaw } from "../naming.ts";
import styles from "./commands.module.css";
import { BandwidthRow, FormatChoice, PoolRow, usePools } from "./JobFields.tsx";

/** Each disk stays where the original is. */
const same = "";

export function CloneSheet({ close }: { close: () => void }) {
  const { session, cluster, machine, state } = useMachine(), configuration = configurationOf(state), isTemplate = machine.state.is === "template", others = cluster.machines;
  const [name, setName] = useState(() => copyName(machine, others)), [number, setNumber] = useState(""), [pool, setPool] = useState(""), [bandwidth, setBandwidth] = useState<number | null>(null);
  // A linked clone is what Proxmox makes of a template unless told otherwise, and it takes a second.
  const [isFull, setFull] = useState(!isTemplate), [node, setNode] = useState(machine.node), [chosen, setChosen] = useState<string>(), [format, setFormat] = useState<DiskFormat>();
  const pools = usePools(session.link), snapshots = (valueOf(state.snapshots) ?? []).toReversed(), obstacles = obstaclesTo("clone", machine, configuration, valueOf(state.snapshots)?.length);
  // Proxmox does not copy the disks of a container under its feet.
  const canCopyPresent = machine.kind === "virtualMachine" || !loadOf(machine), [picked, setPicked] = useState<string>(), snapshot = picked ?? (canCopyPresent ? undefined : snapshots[0]?.name);
  useEffect(() => void attempt(() => nextNumber(session.link)).then(answer => "value" in answer && setNumber(typed => typed || answer.value)), [session]);

  const disks = ownDisks(configuration).filter(({ use }) => use.is !== "unused"), origins = storagesOf(disks), isElsewhere = node !== machine.node;
  const storages = diskStorages(cluster, machine).filter(({ isShared }) => !isElsewhere || isShared), place = storages.find(storage => storage.name === chosen);
  // On another host only when it reaches everything the original is made of, down to the disc in its drive.
  const shared = new Set(cluster.storages.filter(({ isShared }) => isShared).map(({ name }) => name)), canTravel = disksOf(configuration).every(disk => disk.use.is === "unused" || !storageOf(disk) || shared.has(storageOf(disk)!));
  const nodes = cluster.nodes.filter(({ id, load }) => id === machine.node || (load && canTravel)), flaw = nameFlaw(name), numberTrouble = number ? numberFlaw(number, others) : undefined;
  const put = (storage: string) => {
    const target = storages.find(({ name }) => name === storage);
    setChosen(storage || undefined);
    setFormat(target && holdsFiles(target) ? "qcow2" : undefined);
  };
  const confirm = () => void session.launch({
    is: "clone",
    options: { id: Number(number), name, isFull, storage: isFull ? chosen : undefined, format: isFull ? format : undefined, bandwidth: isFull ? bandwidth : null, snapshot, node: isElsewhere ? node : undefined, pool: pool || undefined },
  }, machine);

  return (
    <Sheet icon={CopyPlus} title={`Cloner ${machine.name}`} confirmation="Cloner" isReady={!obstacles.length && !!number && !flaw && !numberTrouble && (canCopyPresent || !!snapshot)} close={close} confirm={confirm}>
      {obstacles.length > 0 ? <Obstacles obstacles={obstacles} leave={close} /> : (
        <>
          <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) 164px", gap: 12, alignItems: "start" }}>
            <Titled title="Nom"><CheckedField label="Nom" value={name} set={setName} flaw={flaw} /></Titled>
            <Titled title="Numéro"><CheckedField label="Numéro" inputMode="numeric" value={number} set={setNumber} flaw={numberTrouble} /></Titled>
          </div>
          {isTemplate && (
            <Titled title="Copie">
              <ChoiceCards
                label="Copie" narrowest={200} value={isFull ? "full" : "linked"} set={kind => setFull(kind === "full")}
                cards={[{ value: "linked", title: "Liée au modèle", detail: "Ne garde que ses différences", picture: <CopyPicture isFull={false} /> }, { value: "full", title: "Complète", detail: "Vit sans le modèle", picture: <CopyPicture isFull /> }]}
              />
            </Titled>
          )}
          {snapshots.length > 0 && (
            <Titled title="À partir de">
              <div role="radiogroup" aria-label="À partir de" className={styles.moments}>
                <Moment icon={Clock} title="Maintenant" detail={canCopyPresent ? standing(machine, cluster).text : "Une fois éteinte"} isChosen={!snapshot} isOff={!canCopyPresent} choose={() => setPicked(undefined)} />
                {snapshots.map(({ name, takenAt }) => <Moment key={name} icon={Camera} title={name} detail={takenAt ? precise(takenAt) : ""} isChosen={snapshot === name} choose={() => setPicked(name)} />)}
              </div>
            </Titled>
          )}
          {nodes.length > 1 && (
            <Titled title="Serveur">
              <Picker label="Serveur" value={node} choices={nodes.map(({ id }) => ({ value: id, title: id }))} set={next => { setNode(next); put(same); }} />
            </Titled>
          )}
          {isFull && (
            <Titled title="Stockage">
              <CopyPlace storages={storages} origins={origins} size={sizeOfAll(disks)} value={place ? place.name : same} set={put} />
            </Titled>
          )}
          {(isFull || pools.length > 0) && (
            <Advanced>
              {isFull && machine.kind === "virtualMachine" && format && <FormatChoice value={format} set={setFormat} />}
              <div>
                {isFull && <BandwidthRow value={bandwidth} set={setBandwidth} />}
                <PoolRow pools={pools} value={pool} set={setPool} />
              </div>
            </Advanced>
          )}
        </>
      )}
    </Sheet>
  );
}

const Moment = ({ icon: Icon, title, detail, isChosen, isOff = false, choose }: { icon: LucideIcon; title: string; detail: string; isChosen: boolean; isOff?: boolean; choose: () => void }) => (
  <button type="button" role="radio" aria-checked={isChosen} disabled={isOff} onClick={choose}>
    <Icon size={16} strokeWidth={1.9} aria-hidden />
    <span>
      <b>{title}</b>
      <small>{detail}</small>
    </span>
  </button>
);

/** The disks of the template in grey, what is written for the clone in orange. */
function CopyPicture({ isFull }: { isFull: boolean }) {
  const Way = isFull ? ArrowRight : Link2, layers = [0, 1, 2, 3];
  return (
    <div className={styles.copies}>
      <div>{layers.map(layer => <i key={layer} className={styles.kept} />)}</div>
      <Way size={15} strokeWidth={2.2} />
      <div>{layers.map(layer => <i key={layer} className={isFull || layer === 0 ? styles.written : ""} />)}</div>
    </div>
  );
}
