import { Hash, Minus } from "lucide-react";
import { useState } from "react";
import { Button, Segments } from "../../design/buttons.tsx";
import { ChoiceCards, IconButton, Picker } from "../../design/controls.tsx";
import { Block } from "../../design/parts.tsx";
import { diskStorages } from "../../proxmox/cluster.ts";
import { diskIn, isPlanned, storageOf } from "../../proxmox/configuration/disks.ts";
import { firmware, virtual } from "../../proxmox/configuration/settings.ts";
import { useMachine } from "../context.ts";
import { configurationOf, keptOf, valueOf } from "../file.ts";
import { FoundArea, MarkOf, OptionRow } from "../marks.tsx";
import { Aside, PickerRow, SwitchRow, useSetting } from "../rows.tsx";
import optionStyles from "../options/options.module.css";
import { board } from "./entries.ts";
import styles from "./hardware.module.css";
import { keep, unplug } from "./part.ts";
import { ChipsetPicture, FirmwarePicture } from "./pictures.tsx";

/** The motherboard a virtual machine believes it has: a family, and the version of it when it is held to one. The latest i440fx is what Proxmox does when nothing is written. */
export function readChipset(text: string): { family: "i440fx" | "q35"; version: string } | undefined {
  if (text === "" || text === "pc") return { family: "i440fx", version: "" };
  if (text === "q35") return { family: "q35", version: "" };
  const [, family, version] = text.match(/^pc-(i440fx|q35)-(.+)$/) ?? [];
  return family && version ? { family: family as "i440fx" | "q35", version } : undefined;
}
const writeChipset = (family: "i440fx" | "q35", version = "") => (version ? `pc-${family}-${version}` : family === "q35" ? "q35" : "");

const controllers = [{ value: "virtio-scsi-single", title: "VirtIO SCSI single" }, { value: "virtio-scsi-pci", title: "VirtIO SCSI" }, { value: "lsi", title: "LSI 53C895A" }, { value: "lsi53c810", title: "LSI 53C810" }, { value: "megasas", title: "MegaRAID SAS" }, { value: "pvscsi", title: "VMware PVSCSI" }];

/** What the machine finds before its system: firmware, chipset, disk controller. */
export function FirmwareBlock() {
  const { file, state, known, machine } = useMachine(), [bios, setBios] = useSetting(virtual.firmware), [written, setChipset] = useSetting(virtual.chipset), [iommu, setIOMMU] = useSetting(virtual.virtualIOMMU), chipset = readChipset(written);
  const versions = (known.offers[machine.node]?.chipsets ?? []).map(readChipset).filter(offer => offer && offer.family === chipset?.family && offer.version).map(offer => ({ value: offer!.version, title: offer!.version }));
  const choose = (family: "i440fx" | "q35") => {
    const kept = keptOf(state);
    if (family === chipset?.family) return;
    // In the version it had. Intel's IOMMU only exists on q35.
    file.edit(configuration => (readChipset(kept.get(virtual.chipset))?.family === family ? configuration.withOption("machine", kept.options.machine) : configuration.with(virtual.chipset, writeChipset(family)).with(virtual.virtualIOMMU, family !== "q35" && iommu === "intel" ? "" : iommu)));
  };
  return (
    <Block title="Carte mère">
      <div className={optionStyles.halves}>
        <div style={{ gap: 10 }}>
          <FoundArea options={[board.firmware]}>
            <div className={optionStyles.caption}>{board.firmware.title}<MarkOf of={board.firmware} /></div>
            <ChoiceCards label={board.firmware.title} narrowest={148} value={bios} set={setBios} cards={[{ value: "seabios", title: "SeaBIOS", help: "Le BIOS classique\u00A0: marche partout, sans disque à part.", picture: <FirmwarePicture /> }, { value: "ovmf", title: "UEFI", help: "Demandé par Windows 11, Secure Boot et les cartes graphiques passées à la machine.", picture: <FirmwarePicture isUEFI /> }]} />
          </FoundArea>
          <div>
            {bios === "ovmf" && <FirmwareDisk />}
            <PickerRow option={board.controller} choices={controllers} width={172} help={"«\u00A0Single\u00A0» donne à chaque disque son propre contrôleur, et son propre fil d’exécution s’il le demande."} />
          </div>
        </div>
        <div style={{ gap: 10 }}>
          <FoundArea options={[board.chipset]}>
            <div className={optionStyles.caption}>{board.chipset.title}<MarkOf of={board.chipset} /></div>
            <ChoiceCards label={board.chipset.title} narrowest={148} value={chipset?.family} set={choose} cards={[{ value: "i440fx", title: "i440fx", help: "L’ancien, avec des emplacements PCI.", picture: <ChipsetPicture /> }, { value: "q35", title: "q35", help: "Le récent, avec des emplacements PCI Express.", picture: <ChipsetPicture isExpress /> }]} />
          </FoundArea>
          <div>
            {chipset && <OptionRow option={{ ...board.chipset, title: "Version", icon: Hash }}><Picker label="Version" value={chipset.version} choices={[{ value: "", title: "La plus récente" }, ...versions]} set={version => setChipset(writeChipset(chipset.family, version))} width={172} /></OptionRow>}
            <OptionRow option={board.iommu} help={"IOMMU virtuelle\u00A0: laisse la machine confier à son tour ses cartes à d’autres machines."}><Segments label={board.iommu.title} choices={[{ value: "", title: "Aucune" }, ...(chipset?.family === "q35" ? [{ value: "intel", title: "Intel" }] : []), { value: "virtio", title: "VirtIO" }]} value={iommu} choose={setIOMMU} /></OptionRow>
          </div>
        </div>
      </div>
    </Block>
  );
}

const slot = "efidisk0";

/** Where UEFI keeps its settings. Without it, the machine forgets them each time it stops. */
function FirmwareDisk() {
  const { file, state, cluster, machine } = useMachine(), configuration = configurationOf(state), disk = diskIn(configuration, slot), storages = diskStorages(cluster, machine).map(({ name }) => name), [chosen, setChosen] = useState<string>(), storage = chosen ?? storages[0], [hasKeys] = useSetting(firmware.hasSecureBootKeys);
  if (disk) return (
    <>
      <OptionRow option={board.disk}><div className={styles.slot}><Aside>{storageOf(disk) ?? disk.volume}</Aside>{isPlanned(disk) && <IconButton icon={Minus} label="Ne pas ajouter ce disque" onClick={() => unplug(file, slot)} />}</div></OptionRow>
      {isPlanned(disk) ? <SwitchRow option={board.keys} help="Celles de Microsoft et des distributions, choisies à la création du disque." /> : <OptionRow option={board.keys} help="Choisies à la création du disque."><Aside>{hasKeys ? "Installées" : "Absentes"}</Aside></OptionRow>}
    </>
  );
  if (valueOf(state.setup)?.current.options[slot] !== undefined) return <OptionRow option={board.disk} help="Il est encore là jusqu’au prochain démarrage, avec ses réglages."><Button onClick={() => keep(file, state, slot)}>Garder</Button></OptionRow>;
  return (
    <OptionRow option={board.disk} help="Sans lui, la machine oublie ses réglages UEFI à chaque arrêt.">
      {storage ? <div className={styles.slot}><Picker label="Stockage du disque UEFI" value={storage} choices={storages.map(name => ({ value: name, title: name }))} set={setChosen} /><Button onClick={() => file.edit(configuration => configuration.withOption(slot, `${storage}:1,efitype=4m,pre-enrolled-keys=1`))}>Ajouter</Button></div> : <Aside>Aucun stockage ne prend de disque</Aside>}
    </OptionRow>
  );
}
