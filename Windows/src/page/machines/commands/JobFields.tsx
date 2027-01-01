import { Gauge as Speed, Layers } from "lucide-react";
import { useEffect, useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { AnswerRow, NumberField, Picker, Titled } from "../../design/controls.tsx";
import { type DiskFormat, diskFormats } from "../../proxmox/configuration/disks.ts";
import { type Pool, readingPools } from "../../proxmox/pools.ts";
import { attempt, type Link } from "../../servers/link.ts";

// What several jobs ask for, each on a line of its window.

/** How fast a copy may go. Proxmox counts in KiB a second, people in megabytes. */
export const BandwidthRow = ({ value, set }: { value: number | null; set: (value: number | null) => void }) => (
  <AnswerRow icon={Speed} title="Débit maximal" help="0 passe outre la limite du serveur">
    <NumberField label="Débit maximal" unit="Mo/s" max={1_000_000} placeholder="Selon le serveur" width={150} value={value === null ? null : Math.floor(value / 1024)} set={typed => set(typed === null ? null : typed * 1024)} />
  </AnswerRow>
);

/** The pool a new machine goes in. Nothing shows on a server without any. */
export const PoolRow = ({ pools, value, set }: { pools: Pool[]; value: string; set: (pool: string) => void }) =>
  pools.length > 0 && (
    <AnswerRow icon={Layers} title="Pool">
      <Picker label="Pool" value={value} set={set} choices={[{ value: "", title: "Aucun" }, ...pools.map(({ id }) => ({ value: id, title: id }))]} />
    </AnswerRow>
  );

/** None as long as the server has not said, or when it does not want to. */
export function usePools(link: Link): Pool[] {
  const [pools, setPools] = useState<Pool[]>([]);
  useEffect(() => void attempt(() => readingPools(link)).then(answer => "value" in answer && setPools(answer.value)), [link]);
  return pools;
}

/** What a disk is written in, on a storage made of files. */
export const FormatChoice = ({ value, set }: { value: DiskFormat; set: (format: DiskFormat) => void }) => (
  <Titled title="Format">
    <div title="qcow2 est le seul à garder des instantanés sur un stockage fait de fichiers" style={{ display: "flex" }}>
      <Segments label="Format" choices={diskFormats.map(format => ({ value: format, title: format }))} value={value} choose={set} />
    </div>
  </Titled>
);
