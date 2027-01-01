import { ArrowLeftRight, CircleArrowOutUpRight, CircleMinus, Cloud, Disc, CircuitBoard, Folder, HardDrive, type LucideIcon, Plus, ShieldCheck, SlidersHorizontal, Trash2, Unplug, X, ArrowUpFromLine } from "lucide-react";
import { useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { IconButton } from "../../design/controls.tsx";
import { amount, amountOf } from "../../design/format.ts";
import { Gauge } from "../../design/Gauge.tsx";
import { Anchored, MoreMenu, NativeMenu, type Question, QuestionPopover } from "../../design/overlays.tsx";
import { Block } from "../../design/parts.tsx";
import { loadOf } from "../../proxmox/cluster.ts";
import { canGrow, type Disk, disksOf, formatOf, isCloudInit, storageOf } from "../../proxmox/configuration/disks.ts";
import { disk as diskSettings, settings } from "../../proxmox/configuration/settings.ts";
import { fileName } from "../../proxmox/volumes.ts";
import { useMachine } from "../context.ts";
import { configurationOf, waitingOptions } from "../file.ts";
import { FoundArea } from "../marks.tsx";
import { DiscSheet } from "./DiscSheet.tsx";
import { DiskSheet } from "./DiskSheet.tsx";
import { type DiskCommand, type DiskSituation, destinationsOf, disksInOrder, obstacleTo, peersOf, shownSize, wordsOf } from "./drives.ts";
import { drives } from "./entries.ts";
import styles from "./hardware.module.css";
import { GiveSheet, GrowSheet, MoveSheet } from "./JobSheets.tsx";
import { PartRow } from "./PartRow.tsx";
import { everythingIn, Part, plug, presenceOf, unplug } from "./part.ts";
import { type SystemDrive, SystemDriveSheet } from "./SystemDriveSheet.tsx";
import { VolumeSheet } from "./VolumeSheet.tsx";

/** What the drives of a machine open over its page. */
type Open = { is: "disk" | "volume"; purpose: "new" | "change" | "plugBack"; slot?: string } | { is: "folder" } | { is: "disc"; slot?: string } | { is: "system"; drive: SystemDrive } | { is: "grow" | "move" | "give"; disk: Disk };

/** The disks and drives of a machine, and everything that can be done with them. */
export function DrivesBlock() {
  const { state, machine } = useMachine(), [opened, open] = useState<Open>(), everything = everythingIn(state), disks = disksInOrder(everything), isContainer = machine.kind === "container", close = () => open(undefined);
  const has = (slot: string) => (everything.options[slot] === undefined ? undefined : "La machine en a déjà un");
  const item = (title: string, icon: LucideIcon, target: Open, obstacle?: string) => ({ title, icon, isOff: !!obstacle, help: obstacle, choose: () => open(target) });
  const families = isContainer
    ? [[item("Volume…", HardDrive, { is: "volume", purpose: "new" }), item("Dossier du serveur…", Folder, { is: "folder" })]]
    : [
        [item("Disque…", HardDrive, { is: "disk", purpose: "new" }), item("Lecteur CD/DVD…", Disc, { is: "disc" })],
        [
          item("Disque UEFI…", CircuitBoard, { is: "system", drive: "firmware" }, has("efidisk0") ?? (everything.options.bios === "ovmf" ? undefined : "Avec le micrologiciel UEFI")),
          item("Module TPM…", ShieldCheck, { is: "system", drive: "trusted" }, has("tpmstate0")),
          item("Disque cloud-init…", Cloud, { is: "system", drive: "cloudInit" }, disksOf(everything).some(isCloudInit) ? "La machine en a déjà un" : undefined),
        ],
      ];
  return (
    <Block title="Disques" count={disks.length || "Aucun"} actions={<span style={{ anchorName: "--add-disk" } as React.CSSProperties}><Button icon={Plus} popoverTarget="add-disk">Ajouter</Button><NativeMenu id="add-disk" anchor="--add-disk" families={families} /></span>}>
      {disks.length > 0 && <FoundArea options={Object.values(drives)}>{disks.map(disk => <DriveRow key={disk.slot} disk={disk} open={open} />)}</FoundArea>}
      {opened?.is === "disk" && <DiskSheet purpose={opened.purpose} slot={opened.slot} close={close} />}
      {opened?.is === "volume" && <VolumeSheet purpose={opened.purpose} slot={opened.slot} close={close} />}
      {opened?.is === "folder" && <VolumeSheet purpose="newFolder" close={close} />}
      {opened?.is === "disc" && <DiscSheet slot={opened.slot} close={close} />}
      {opened?.is === "system" && <SystemDriveSheet drive={opened.drive} close={close} />}
      {opened?.is === "grow" && <GrowSheet disk={opened.disk} close={close} />}
      {opened?.is === "move" && <MoveSheet disk={opened.disk} close={close} />}
      {opened?.is === "give" && <GiveSheet disk={opened.disk} close={close} />}
    </Block>
  );
}

const iconOf = (disk: Disk): LucideIcon => {
  switch (disk.use.is) {
    case "data": return HardDrive;
    case "folder": return disk.volume.startsWith("/") ? Folder : HardDrive;
    case "firmware": return CircuitBoard;
    case "trusted": return ShieldCheck;
    case "unused": return Unplug;
    case "media": return isCloudInit(disk) ? Cloud : Disc;
  }
};

/** One disk or drive of a machine. */
function DriveRow({ disk, open }: { disk: Disk; open: (target: Open) => void }) {
  const { file, state, known, cluster, machine } = useMachine(), { slot, use } = disk, [question, setQuestion] = useState<Question>(), { title, facts } = wordsOf(disk, everythingIn(state)), isVolume = storageOf(disk) !== undefined && use.is !== "media", job = known.jobs[machine.id];
  const situation: DiskSituation = {
    kind: machine.kind, isOn: !!loadOf(machine), isBusy: !!job && !job.failure, isProtected: configurationOf(state).get(settings.isProtected), change: slot in state.edits ? "unapplied" : waitingOptions(state).includes(slot) ? "waitingForRestart" : undefined,
    hasOtherStorage: destinationsOf(disk, machine, cluster).length > 0, hasOtherMachine: peersOf(machine, cluster).length > 0,
  };
  const obstacle = (command: DiskCommand) => obstacleTo(command, disk, situation), isDisc = use.is === "media" && !isCloudInit(disk), hasOptions = use.is === "data" || use.is === "folder", kind = machine.kind === "container" ? "volume" : "disk";
  const command = (isOffered: boolean, command: DiskCommand, title: string, icon: LucideIcon, choose: () => void, isDangerous = false) => (isOffered ? [{ title, icon, isDangerous, isOff: !!obstacle(command), help: obstacle(command), choose }] : []);
  const families = [
    isDisc && disk.volume !== "none" ? [{ title: "Éjecter", icon: ArrowUpFromLine, choose: () => plug(file, emptied(new Part(slot, configurationOf(state)))) }] : [],
    [
      ...command(isVolume, "move", formatOf(disk) ? "Déplacer ou convertir…" : "Déplacer vers un autre stockage…", CircleArrowOutUpRight, () => open({ is: "move", disk })),
      ...command(isVolume && slot !== "rootfs" && use.is !== "firmware" && use.is !== "trusted", "give", "Transférer à une autre machine…", ArrowLeftRight, () => open({ is: "give", disk })),
    ],
    [
      // The volume of a disk stays on its storage. That of cloud-init goes with it, and a folder or an image was never the machine's.
      ...command(use.is !== "unused" && slot !== "rootfs", "unplug", isVolume ? "Débrancher" : "Retirer", CircleMinus, () => unplug(file, slot)),
      ...command(use.is === "unused", "destroy", "Détruire…", Trash2, () => setQuestion({ text: `Détruire ${fileName(disk.volume)}\u00A0?`, consequence: "Tout ce qu’il contient sera perdu pour de bon une fois les modifications appliquées.", confirmation: "Détruire", perform: () => unplug(file, slot) }), true),
    ],
  ];
  const isPlanned = presenceOf(state, slot) === "planned", edit = () => open(isDisc ? { is: "disc", slot } : { is: kind, purpose: "change", slot });
  return (
    <Anchored>
      {(anchor, hook) => (
        <div style={hook}>
          <PartRow slot={slot} icon={iconOf(disk)} title={title} facts={facts} farewell={use.is === "unused" ? "Sera détruit" : isVolume ? "Sera débranché" : "Sera retiré"} isLossy={use.is === "unused"} about={<Size disk={disk} />}>
            {isPlanned ? (
              <>
                {(hasOptions || isDisc) && <IconButton icon={SlidersHorizontal} label="Modifier" onClick={edit} />}
                <IconButton icon={X} label="Ne pas ajouter" onClick={() => unplug(file, slot)} />
              </>
            ) : (
              <>
                {canGrow(disk) && <Button disabled={!!obstacle("grow")} title={obstacle("grow")} onClick={() => open({ is: "grow", disk })}>Agrandir</Button>}
                {hasOptions && <IconButton icon={SlidersHorizontal} label="Options" onClick={edit} />}
                {isDisc && <Button onClick={edit}>Changer</Button>}
                {use.is === "unused" && <Button onClick={() => open({ is: kind, purpose: "plugBack", slot })}>Rebrancher</Button>}
                {families.some(({ length }) => length) && <MoreMenu label="Autres actions" families={families} />}
              </>
            )}
          </PartRow>
          <QuestionPopover anchor={anchor} question={question} close={() => setQuestion(undefined)} />
        </div>
      )}
    </Anchored>
  );
}

function Size({ disk }: { disk: Disk }) {
  const { machine } = useMachine(), total = shownSize(disk), used = disk.slot === "rootfs" ? loadOf(machine)?.disk : undefined;
  // Only a container says how full its system disk is.
  return total !== undefined && <span className={styles.size}>{used !== undefined && <Gauge reading={Math.min(1, used / total)} color="var(--disk)" />}{used !== undefined ? amountOf(used, total) : amount(total)}</span>;
}

/** A drive with another disc in it. The size written there is that of the one before. */
export const holding = (part: Part, volume: string): Part => {
  const size = { id: "size", option: part.slot, read: () => "", write: (configuration: Parameters<ReturnType<typeof diskSettings.volume>["write"]>[0]) => configuration.edit(part.slot, fields => fields.with("size", undefined)) };
  return part.get(diskSettings.volume) === volume ? part : part.with(() => size, "").with(diskSettings.volume, volume);
};
const emptied = (part: Part) => holding(part, "none");
