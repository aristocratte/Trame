import { Archive, CalendarMinus, Camera, FileQuestionMark, HardDrive, type LucideIcon, Trash2 } from "lucide-react";
import { useEffect, useState } from "react";
import { AnswerRow, Switch, TextField, Titled } from "../../design/controls.tsx";
import { amount } from "../../design/format.ts";
import { Sheet } from "../../design/overlays.tsx";
import { IconTile } from "../../design/parts.tsx";
import { volumesOn } from "../../proxmox/calls.ts";
import type { Cluster, Machine } from "../../proxmox/cluster.ts";
import type { Configuration } from "../../proxmox/configuration/configuration.ts";
import { disksOf, ownDisks, sizeOfAll } from "../../proxmox/configuration/disks.ts";
import { fileName, type Volume } from "../../proxmox/volumes.ts";
import { attempt, type Link } from "../../servers/link.ts";
import { counted } from "../../words/french.ts";
import { obstaclesTo, refusalOf } from "../commands.ts";
import { useMachine } from "../context.ts";
import { configurationOf, valueOf } from "../file.ts";
import { Obstacles, situationOf } from "../MachineHeader.tsx";
import styles from "./commands.module.css";

export function DeleteSheet({ close }: { close: () => void }) {
  const target = useMachine(), { session, cluster, machine, state } = target, configuration = configurationOf(state), [typed, setTyped] = useState(""), [forgets, setForgets] = useState(false), [destroysStrays, setDestroysStrays] = useState(false);
  /** Disks that carry its number and that its configuration does not know. Nothing until every storage has answered. */
  const [strays, setStrays] = useState<Volume[]>();
  useEffect(() => void attempt(() => findStrays(session.link, cluster, machine, configuration)).then(answer => "value" in answer && setStrays(answer.value)), [session, machine.id]);

  const obstacles = obstaclesTo("delete", machine, configuration, undefined), disks = ownDisks(configuration), snapshots = valueOf(state.snapshots)?.length ?? 0, backups = valueOf(state.backups) ?? [];
  const isReady = !obstacles.length && typed === machine.name && !refusalOf("delete", situationOf(target));
  return (
    <Sheet icon={Trash2} title={`Supprimer ${machine.name}`} confirmation="Supprimer" isReady={isReady} isDangerous width={520} close={close} confirm={() => void session.launch({ is: "delete", forgets, destroysUnlistedDisks: destroysStrays }, machine)}>
      {obstacles.length > 0 ? <Obstacles obstacles={obstacles} leave={close} /> : (
        <>
          <div className={styles.fates}>
            {disks.length > 0 && <Fate icon={HardDrive} title={counted(disks.length, "disque")} detail={`${amount(sizeOfAll(disks))} effacés`} isLost />}
            {snapshots > 0 && <Fate icon={Camera} title={counted(snapshots, "instantané")} detail={snapshots > 1 ? "Effacés" : "Effacé"} isLost />}
            {backups.length > 0 && <Fate icon={Archive} title={counted(backups.length, "sauvegarde")} detail={`${backups.length > 1 ? "Gardées" : "Gardée"} sur ${[...new Set(backups.map(({ storage }) => storage.name))].sort().join(", ")}`} />}
          </div>
          <div>
            <AnswerRow icon={CalendarMinus} title="La retirer aussi des tâches planifiées" help="Sauvegardes planifiées, réplication et haute disponibilité (purge).">
              <Switch label="La retirer aussi des tâches planifiées" isOn={forgets} set={setForgets} />
            </AnswerRow>
            <AnswerRow icon={FileQuestionMark} title="Effacer aussi ses disques orphelins" help="Ceux qui portent son numéro sans être dans sa configuration (destroy-unreferenced-disks).">
              <span style={{ marginLeft: "auto", color: "var(--secondary)" }}>{strays && (strays.length ? amount(strays.reduce((sum, { size }) => sum + size, 0)) : "Aucun")}</span>
              <span style={{ marginLeft: 0 }}><Switch label="Effacer aussi ses disques orphelins" isOn={destroysStrays} set={setDestroysStrays} disabled={strays?.length === 0} /></span>
            </AnswerRow>
          </div>
          <Titled title={`Écrivez «\u00A0${machine.name}\u00A0» pour confirmer`}>
            <TextField label="Nom de la machine" value={typed} set={setTyped} autoFocus />
          </Titled>
        </>
      )}
    </Sheet>
  );
}

/** What becomes of something that belongs to the machine. */
const Fate = ({ icon, title, detail, isLost }: { icon: LucideIcon; title: string; detail: string; isLost?: boolean }) => (
  <div>
    <IconTile icon={icon} tint={isLost ? "var(--danger)" : "var(--good)"} />
    <span>
      <b>{title}</b>
      <small>{detail}</small>
    </span>
  </div>
);

async function findStrays(link: Link, { storages }: Cluster, machine: Machine, configuration: Configuration): Promise<Volume[]> {
  // By name: a disk that hangs on a template has a longer path in a configuration than on its storage.
  const nameOf = (volume: string) => volume.split(/[:/]/).at(-1), known = new Set(disksOf(configuration).map(({ volume }) => nameOf(volume)));
  const reached = storages.filter(({ usage, isShared, node }) => usage && (isShared || node === machine.node)), found = await Promise.all(reached.map(storage => volumesOn(link, { node: machine.node, name: storage.name }, { vmid: String(machine.id) })));
  // The memory kept by a snapshot goes away with it.
  return found.flat().filter(({ id, machine: owner, content }) => owner === machine.id && ["images", "rootdir"].includes(content) && !known.has(nameOf(id)) && !fileName(id).includes("-state-"));
}
