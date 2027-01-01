import { Boxes, FileText, Folder, Grid3x3, HardDrive, Layers, type LucideIcon, Minimize2, ShieldCheck } from "lucide-react";
import { useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { Advanced, AnswerRow, CheckedField, ChoiceCards, Picker, Switch, Titled, Toggles } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { ChoiceLines } from "../../machines/hardware/Choices.tsx";
import { type DiskPlan, fewestDisks, type HostDisk, makePool, type Redundancy } from "../../proxmox/hostDisks.ts";
import { withDe } from "../../words/french.ts";
import { useHost } from "../host.ts";
import { nameOf, natureOf, shortPath } from "./words.ts";

const shapes: { value: DiskPlan["shape"]; title: string; icon: LucideIcon; help: string }[] = [
  { value: "zfs", title: "ZFS", icon: ShieldCheck, help: "Vérifie et répare ce qu’il contient, résiste à un disque en panne. Demande de la mémoire." }, { value: "directory", title: "Dossier", icon: Folder, help: "Un système de fichiers ordinaire, monté dans /mnt/pve." },
  { value: "lvmthin", title: "LVM-thin", icon: Layers, help: "Instantanés rapides, et les disques ne prennent que ce qui est écrit." }, { value: "lvm", title: "LVM", icon: Boxes, help: "Sans instantanés. Pour un disque partagé entre plusieurs serveurs." },
];
const outcomes: Record<Redundancy, string> = {
  single: "Tout est perdu (un seul disque ou à la suite)", mirror: "Miroir\u00A0: tout reste, tant qu’un disque tient", raid10: "RAID 10\u00A0: miroirs mis bout à bout", raidz: "RAID-Z\u00A0: un disque peut lâcher", raidz2: "RAID-Z2\u00A0: deux disques peuvent lâcher", raidz3: "RAID-Z3\u00A0: trois disques peuvent lâcher",
};

/** Makes something of free disks, for machines and backups to live on. */
export function PlanSheet({ disks, follow, close }: { disks: HostDisk[]; follow: (title: string, begin: () => Promise<string>) => void; close: () => void }) {
  const { session: { link }, cluster, node } = useHost(), [plan, setPlan] = useState<DiskPlan>({ name: "", shape: "zfs", disks: disks.map(({ path }) => path), redundancy: disks.length > 1 ? "mirror" : "single", fileSystem: "ext4", compression: "on", sectorSize: 12, addsStorage: true });
  const { name, shape, redundancy } = plan, isZFS = shape === "zfs", change = (news: Partial<DiskPlan>) => setPlan(plan => ({ ...plan, ...news })), choices = disks.map(disk => ({ value: disk.path, title: `${nameOf(disk)}\u2003${natureOf(disk)}\u2003${shortPath(disk.path)}` }));
  const flaw = !name ? undefined : cluster.storages.some(storage => storage.name === name) ? "Un stockage porte déjà ce nom" : /^[a-z][\w.-]*[a-z0-9]$/i.test(name) ? undefined : name.length === 1 ? "Deux caractères au moins" : "Lettres, chiffres et tirets", isReady = !!name && !flaw && plan.disks.length > 0 && (!isZFS || fewestDisks[redundancy] <= plan.disks.length);
  const choose = (disks: string[]) => change({ disks, redundancy: fewestDisks[redundancy] > disks.length ? (disks.length > 1 ? "mirror" : "single") : redundancy });
  return (
    <Sheet icon={Layers} title="Nouvel espace" confirmation="Effacer et créer" isReady={isReady} isDangerous width={640} close={close} confirm={() => follow(`Création ${withDe(name)}`, () => makePool(link, node, plan))}>
      <Titled title="Genre"><ChoiceCards label="Genre" cards={shapes.map(({ icon: Icon, ...shape }) => ({ ...shape, picture: <Icon size={26} strokeWidth={1.5} /> }))} value={shape} set={shape => change({ shape, disks: shape === "zfs" ? plan.disks : plan.disks.slice(0, 1) })} /></Titled>
      <Titled title={isZFS ? "Disques" : "Disque"}>{isZFS ? <Toggles label="Disques" choices={choices} values={plan.disks} set={choose} /> : <ChoiceLines label="Disque" lines={choices} value={plan.disks[0] ?? ""} set={disk => choose([disk])} />}</Titled>
      {isZFS && <Titled title="Si un disque lâche"><Picker label="Si un disque lâche" value={redundancy} set={redundancy => change({ redundancy })} choices={(Object.keys(fewestDisks) as Redundancy[]).filter(name => fewestDisks[name] <= Math.max(1, plan.disks.length)).map(name => ({ value: name, title: outcomes[name] }))} width="100%" /></Titled>}
      <Titled title="Nom"><CheckedField label="Nom" value={name} set={name => change({ name: name.trim() })} placeholder="tank" flaw={flaw} /></Titled>
      <AnswerRow icon={HardDrive} title="Ajouter comme stockage"><Switch label="Ajouter comme stockage" isOn={plan.addsStorage} set={addsStorage => change({ addsStorage })} /></AnswerRow>
      {(isZFS || shape === "directory") && (
        <Advanced>
          {isZFS ? (
            <div>
              <AnswerRow icon={Minimize2} title="Compression"><Picker label="Compression" value={plan.compression} set={compression => change({ compression })} choices={[{ value: "on", title: "LZ4" }, { value: "zstd", title: "Zstandard" }, { value: "gzip", title: "Gzip" }, { value: "zle", title: "ZLE" }, { value: "off", title: "Aucune" }]} width={150} /></AnswerRow>
              <AnswerRow icon={Grid3x3} title="Taille des secteurs" help="ashift"><Segments label="Taille des secteurs" choices={[{ value: "9", title: "512" }, { value: "12", title: "4 Kio" }, { value: "13", title: "8 Kio" }]} value={String(plan.sectorSize)} choose={size => change({ sectorSize: Number(size) })} /></AnswerRow>
            </div>
          ) : <AnswerRow icon={FileText} title="Système de fichiers"><Segments label="Système de fichiers" choices={[{ value: "ext4", title: "ext4" }, { value: "xfs", title: "xfs" }]} value={plan.fileSystem} choose={fileSystem => change({ fileSystem })} /></AnswerRow>}
        </Advanced>
      )}
    </Sheet>
  );
}
