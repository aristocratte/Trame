import { HardDrive } from "lucide-react";
import { ChoiceCards } from "../design/controls.tsx";
import { amount } from "../design/format.ts";
import { Gauge } from "../design/Gauge.tsx";
import { Empty } from "../design/parts.tsx";
import { free, share, type Storage, type Usage } from "../proxmox/cluster.ts";

/** What is taken on a storage, and what is about to be, in bytes. */
export const StorageGauge = ({ usage, added = 0, height }: { usage: Usage; added?: number | undefined; height?: number }) => <Gauge reading={share(usage)} color="var(--disk)" added={usage.total ? added / usage.total : 0} {...(height ? { height } : {})} />;

const noStorage: readonly Storage[] = [];

/** Where something goes: a card for each storage, with how full it is. @param added the size of what is about to be put there, in bytes @param others places that are not one storage */
export function StorageCards<Value extends string>({ storages = noStorage, added, value, set, others = [] }: { storages?: readonly Storage[]; added?: number | undefined; value: Value | undefined; set: (storage: Value) => void; others?: { value: Value; title: string; detail: string }[] }) {
  if (!storages.length && !others.length) return <Empty icon={HardDrive} text="Aucun stockage n’accepte cela ici" />;
  const picture = (storage: Storage) => storage.usage && <div style={{ width: "calc(100% - 28px)" }}><StorageGauge usage={storage.usage} added={value === storage.name ? added : 0} height={30} /></div>;
  return (
    <ChoiceCards
      label="Stockage" narrowest={160} value={value} set={set}
      cards={[
        ...others.map(other => ({ ...other, picture: <HardDrive size={22} strokeWidth={1.6} /> })),
        ...storages.map(storage => ({ value: storage.name as Value, title: storage.name, detail: storage.usage && `${amount(free(storage.usage))} libres`, picture: picture(storage) })),
      ]}
    />
  );
}

/** Where a copy goes, with the room it leaves there. Empty: where the original is, which can be several storages. */
export function CopyPlace({ storages, origins, size, value, set }: { storages: readonly Storage[]; origins: string[]; size: number; value: string; set: (storage: string) => void }) {
  const only = origins.length === 1 ? origins[0] : undefined;
  return <StorageCards storages={storages} added={size} value={value || (only ?? "")} set={storage => set(storage === only ? "" : storage)} others={origins.length > 1 ? [{ value: "", title: "Les mêmes", detail: origins.join(", ") }] : []} />;
}
