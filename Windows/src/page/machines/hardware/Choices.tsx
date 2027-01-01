import { Circle, CircleCheck, HardDrive } from "lucide-react";
import { type PointerEvent, useEffect, useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { NumberField, Picker, Steps, TextField } from "../../design/controls.tsx";
import { amount, number } from "../../design/format.ts";
import { Gauge } from "../../design/Gauge.tsx";
import { Empty, Explanation } from "../../design/parts.tsx";
import { startOf } from "../../design/strokes.ts";
import { volumesOn } from "../../proxmox/calls.ts";
import type { Storage } from "../../proxmox/cluster.ts";
import type { Configuration } from "../../proxmox/configuration/configuration.ts";
import { type Bus, buses } from "../../proxmox/configuration/disks.ts";
import { fileName, type Volume } from "../../proxmox/volumes.ts";
import type { Link } from "../../servers/link.ts";
import { failureOf, type Reading, reading, valueOf } from "../file.ts";
import { allBuses, busOf, busTitles, freeOn, type SizeScale } from "./drives.ts";
import styles from "./hardware.module.css";

/** A list where each deserves a line: an image, a machine, a device of the server. */
export const ChoiceLines = ({ label, lines, value, set }: { label: string; lines: { value: string; title: string; detail?: string }[]; value: string; set: (value: string) => void }) => (
  <div role="radiogroup" aria-label={label} className={styles.lines}>
    {lines.map(line => {
      const isChosen = line.value === value, Mark = isChosen ? CircleCheck : Circle;
      return (
        <button key={line.value} type="button" role="radio" aria-checked={isChosen} onClick={() => set(line.value)}>
          <Mark size={15} strokeWidth={2} aria-hidden />
          <b>{line.title}</b>
          {line.detail && <span>{line.detail}</span>}
        </button>
      );
    })}
  </div>
);

/** The files of one kind on the storages a machine can reach, to choose one. @param absence `Aucune image ISO sur ces stockages` */
export function VolumeChoices({ link, node, storages, content, absence, value, set }: { link: Link; node: string; storages: Storage[]; content: string; absence: string; value: string; set: (volume: string) => void }) {
  const [found, setFound] = useState<Reading<Volume[]>>(), [search, setSearch] = useState(""), volumes = valueOf(found), failure = failureOf(found);
  useEffect(() => {
    void reading(async () => (await Promise.all(storages.map(({ name }) => volumesOn(link, { node, name }, { content })))).flat().sort((a, b) => fileName(a.id).localeCompare(fileName(b.id), "fr", { numeric: true }))).then(setFound);
  }, [link, content]);
  if (failure) return <Explanation>{failure}</Explanation>;
  if (!volumes) return null;
  if (!volumes.length) return <Empty icon={HardDrive} text={absence} />;
  const lines = volumes.filter(({ id }) => fileName(id).toLowerCase().includes(search.toLowerCase())).map(({ id, size }) => ({ value: id, title: fileName(id), detail: [storages.length > 1 && id.split(":")[0], amount(size)].filter(Boolean).join("\u2003") }));
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
      {volumes.length > 8 && <TextField label="Filtrer" placeholder="Filtrer" value={search} set={setSearch} />}
      <ChoiceLines label="Fichier" lines={lines} value={value} set={set} />
    </div>
  );
}

/** The bus and the slot of a drive. Both have been chosen already, and can be changed. */
export function SlotChoice({ taken, slot, set, among = allBuses }: { taken: Configuration; slot: string; set: (slot: string) => void; among?: readonly Bus[] }) {
  const bus = busOf(slot) ?? "scsi";
  // The slot it has belongs to it, even when it is already written in the machine.
  const offered = (bus: Bus) => Array.from({ length: buses[bus] }, (_, rank) => `${bus}${rank}`).filter(other => other === slot || taken.options[other] === undefined);
  return (
    <div className={styles.slot}>
      <Segments label="Bus" choices={among.filter(bus => offered(bus).length).map(bus => ({ value: bus, title: busTitles[bus] }))} value={bus} choose={next => { const [first] = freeOn(next, taken); if (next !== bus && first) set(first); }} />
      <Picker label="Emplacement" value={slot} choices={offered(bus).map(slot => ({ value: slot, title: slot }))} set={set} />
    </div>
  );
}

/** How large a disk will be, in GiB: a bar to drag over what its storage has left, and the exact figure. */
export function SizeField({ size, set, scale, storage }: { size: number; set: (size: number) => void; scale: SizeScale; storage: string }) {
  const { current, free, smallest, largest } = scale, left = free - (size - current), end = Math.min(1, size / largest);
  const drag = (event: PointerEvent<HTMLDivElement>) => {
    const { left, width } = event.currentTarget.getBoundingClientRect();
    if (event.type === "pointerdown") event.currentTarget.setPointerCapture(event.pointerId);
    if (event.buttons & 1) set(scale.at(event.clientX - left, width));
  };
  return (
    <div className={styles.sizes}>
      <div>
        <NumberField label="Taille" value={size} set={typed => typed !== null && set(typed)} canBeEmpty={false} unit="Go" min={smallest} max={131_072} width={104} />
        <Steps label="Taille" value={size} set={set} min={smallest} max={131_072} />
        {current > 0 && <span>{`+${number(size - current)}\u00A0Go`}</span>}
        {/* A storage may promise more than it has: that is a risk, not a mistake. */}
        <span style={left < 0 ? { color: "var(--warning)" } : undefined}>{left < 0 ? `${number(-left)}\u00A0Go de plus que ce qu’il reste sur ${storage}` : `Il restera ${number(Math.round(left))}\u00A0Go sur ${storage}`}</span>
      </div>
      <div onPointerDown={drag} onPointerMove={drag}>
        <Gauge height={30} color="var(--disk)" reading={(stroke, count) => { const at = startOf(stroke) / startOf(count); return at < current / largest ? "lit" : at < end ? "added" : "bare"; }} />
        <i style={{ left: `clamp(3px, ${end * 100}%, 100% - 3px)` }} />
      </div>
    </div>
  );
}
