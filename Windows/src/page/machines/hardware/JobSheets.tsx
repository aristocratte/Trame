import { ArrowLeftRight, CircleArrowOutUpRight, HardDrive } from "lucide-react";
import { useEffect, useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { Titled } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { Explanation } from "../../design/parts.tsx";
import { pathOf } from "../../proxmox/calls.ts";
import { diskStorages, free, holdsFiles, roomiest } from "../../proxmox/cluster.ts";
import { Configuration } from "../../proxmox/configuration/configuration.ts";
import { type Disk, type DiskFormat, diskFormats, formatOf, storageOf } from "../../proxmox/configuration/disks.ts";
import { readSetup } from "../../proxmox/setup.ts";
import { StorageCards } from "../../storages/StorageCards.tsx";
import { reference } from "../../words/machines.ts";
import { useMachine } from "../context.ts";
import { failureOf, type Reading, reading, valueOf } from "../file.ts";
import { ChoiceLines, SizeField, SlotChoice } from "./Choices.tsx";
import { destinationsOf, gibibytes, peersOf, scaleOf, slotFor, takesFormats } from "./drives.ts";

/** Makes a disk larger, right away. */
export function GrowSheet({ disk, close }: { disk: Disk; close: () => void }) {
  const { session, cluster, machine } = useMachine(), storage = diskStorages(cluster, machine).find(({ name }) => name === storageOf(disk)), scale = scaleOf(gibibytes(disk.size), gibibytes(storage?.usage && free(storage.usage))), [size, setSize] = useState(scale.suggestion);
  return (
    <Sheet icon={HardDrive} title={`Agrandir ${disk.slot}`} confirmation={`Agrandir à ${size}\u00A0Go`} close={close} confirm={() => void session.launch({ is: "growDisk", slot: disk.slot, size: size * 1024 ** 3 }, machine)}>
      <div title="Un disque ne se réduit pas ensuite."><SizeField size={size} set={setSize} scale={scale} storage={storageOf(disk) ?? ""} /></div>
    </Sheet>
  );
}

/** Moves a disk to another storage, or writes it in another format, right away. */
export function MoveSheet({ disk, close }: { disk: Disk; close: () => void }) {
  const { session, cluster, machine } = useMachine(), storages = destinationsOf(disk, machine, cluster), own = storageOf(disk);
  // Starts where there is the most room. Its own storage comes last: it only takes the disk in another format.
  const [chosen, setChosen] = useState((roomiest(storages.filter(({ name }) => name !== own)) ?? storages[0])?.name), [wanted, setWanted] = useState<DiskFormat>(), [deletesOriginal, setDeletesOriginal] = useState(false), storage = storages.find(({ name }) => name === chosen);
  const formats = storage && holdsFiles(storage) && takesFormats(disk, machine.kind) ? diskFormats.filter(format => storage.name !== own || format !== formatOf(disk)) : [], format = formats.find(format => format === wanted) ?? formats.find(format => format === "qcow2") ?? formats[0];
  return (
    <Sheet icon={CircleArrowOutUpRight} title={`Déplacer ${disk.slot}`} confirmation="Déplacer" isReady={!!storage} close={close} confirm={() => void (storage && session.launch({ is: "moveDisk", slot: disk.slot, storage: storage.name, format, deletesOriginal }, machine))}>
      <Titled title="Vers"><StorageCards storages={storages} added={disk.size} value={chosen} set={setChosen} /></Titled>
      {format && <Titled title="Format"><div style={{ display: "flex" }}><Segments label="Format" choices={formats.map(format => ({ value: format, title: format }))} value={format} choose={setWanted} /></div></Titled>}
      <Titled title="L’original"><div style={{ display: "flex" }}><Segments label="L’original" choices={[{ value: "keep", title: "Garder, débranché" }, { value: "destroy", title: "Détruire" }]} value={deletesOriginal ? "destroy" : "keep"} choose={choice => setDeletesOriginal(choice === "destroy")} /></div></Titled>
    </Sheet>
  );
}

/** Hands a disk over to another machine of the same kind, on the same node, right away. */
export function GiveSheet({ disk, close }: { disk: Disk; close: () => void }) {
  const { session, cluster, machine } = useMachine(), others = peersOf(machine, cluster), [target, setTarget] = useState(""), [chosen, setChosen] = useState<string>();
  /** What the other machine has, to find a slot that is free. */
  const [found, setFound] = useState<Reading<Configuration>>(), taken = valueOf(found), other = others.find(({ id }) => String(id) === target), slot = chosen ?? (taken && slotFor(disk, machine.kind, taken));
  useEffect(() => {
    let isOver = false;
    setFound(undefined);
    setChosen(undefined);
    if (other) void reading(async () => { const { current, next } = await session.link.get([...pathOf(other), "pending"], readSetup); return new Configuration({ ...current.options, ...next.options }); }).then(answer => !isOver && setFound(answer));
    return () => { isOver = true; };
  }, [target]);
  return (
    <Sheet icon={ArrowLeftRight} title={`Transférer ${disk.slot}`} confirmation="Transférer" isReady={!!other && !!slot} close={close} confirm={() => void (other && slot && session.launch({ is: "giveDisk", slot: disk.slot, machine: other.id, to: slot }, machine))}>
      <Titled title="Machine"><ChoiceLines label="Machine" lines={others.map(other => ({ value: String(other.id), title: other.name, detail: reference(other) }))} value={target} set={setTarget} /></Titled>
      {failureOf(found) && <Explanation>{failureOf(found)!}</Explanation>}
      {taken && slot && machine.kind === "virtualMachine" && <Titled title="Emplacement"><SlotChoice taken={taken} slot={slot} set={setChosen} /></Titled>}
    </Sheet>
  );
}
