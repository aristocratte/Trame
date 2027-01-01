import { CircuitBoard, Cloud, KeyRound, ShieldCheck } from "lucide-react";
import { useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { Advanced, Titled } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { diskStorages, roomiest } from "../../proxmox/cluster.ts";
import { disksOf, storageOf } from "../../proxmox/configuration/disks.ts";
import { disk, firmware } from "../../proxmox/configuration/settings.ts";
import { StorageCards } from "../../storages/StorageCards.tsx";
import { useMachine } from "../context.ts";
import { SlotChoice } from "./Choices.tsx";
import { busesForDiscs, movedInto, slotForDisc } from "./drives.ts";
import { PartSwitch } from "./PartRow.tsx";
import { everythingIn, Part, plug } from "./part.ts";

export type SystemDrive = "firmware" | "trusted" | "cloudInit";
const words = { firmware: { title: "Disque UEFI", icon: CircuitBoard }, trusted: { title: "Module TPM", icon: ShieldCheck }, cloudInit: { title: "Disque cloud-init", icon: Cloud } };

/** The small volumes Proxmox keeps for a virtual machine besides its disks. There is one of each at most. */
export function SystemDriveSheet({ drive, close }: { drive: SystemDrive; close: () => void }) {
  const { file, state, cluster, machine } = useMachine(), taken = everythingIn(state), storages = diskStorages(cluster, machine), { title, icon } = words[drive];
  const [storage, setStorage] = useState(() => disksOf(taken).map(storageOf).find(name => storages.some(storage => storage.name === name)) ?? roomiest(storages)?.name ?? "");
  const [part, setPart] = useState(() => (drive === "firmware" ? Part.of("efidisk0", "efitype=4m,pre-enrolled-keys=1") : drive === "trusted" ? Part.of("tpmstate0", "version=v2.0") : Part.of(slotForDisc(taken) ?? "ide2", "media=cdrom")));
  return (
    // Its size is always the same: the figure only says that it has to be made.
    <Sheet icon={icon} title={title} confirmation="Ajouter" isReady={storages.some(({ name }) => name === storage)} close={close} confirm={() => plug(file, part.with(disk.volume, `${storage}:${drive === "cloudInit" ? "cloudinit" : 1}`))}>
      <Titled title="Stockage"><StorageCards storages={storages} value={storage} set={setStorage} /></Titled>
      {drive === "firmware" && (
        <>
          <PartSwitch part={part} set={setPart} setting={() => firmware.hasSecureBootKeys} icon={KeyRound} title="Clés Secure Boot de Microsoft" help={"Pre-enrolled keys\u00A0: Secure Boot est actif dès le premier démarrage, avec les clés de Microsoft et des distributions."} />
          <Advanced><Titled title="Taille des variables"><div style={{ display: "flex" }} title={"Secure Boot demande 4\u00A0Mo."}><Segments label="Taille des variables" choices={[{ value: "4m", title: "4\u00A0Mo" }, { value: "2m", title: "2\u00A0Mo" }]} value={part.get(() => firmware.diskSize)} choose={size => setPart(part.with(() => firmware.diskSize, size))} /></div></Titled></Advanced>
        </>
      )}
      {drive === "trusted" && <Titled title="Version"><div style={{ display: "flex" }} title="Elle ne pourra plus changer. Windows 11 demande la 2.0."><Segments label="Version" choices={[{ value: "v2.0", title: "TPM 2.0" }, { value: "v1.2", title: "TPM 1.2" }]} value={part.get(() => firmware.trustedModuleVersion)} choose={version => setPart(part.with(() => firmware.trustedModuleVersion, version))} /></div></Titled>}
      {drive === "cloudInit" && <Titled title="Emplacement"><SlotChoice taken={taken} slot={part.slot} among={busesForDiscs} set={slot => setPart(movedInto(part, slot))} /></Titled>}
    </Sheet>
  );
}
