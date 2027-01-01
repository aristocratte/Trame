import { Cable, Cpu, Disc, GripVertical, HardDrive, type LucideIcon, Network } from "lucide-react";
import { Switch } from "../../design/controls.tsx";
import { amount } from "../../design/format.ts";
import { moved, useReorder } from "../../design/reorder.ts";
import { Block, IconTile } from "../../design/parts.tsx";
import { cardSettings } from "../../proxmox/configuration/cards.ts";
import type { Configuration } from "../../proxmox/configuration/configuration.ts";
import { diskIn, storageOf } from "../../proxmox/configuration/disks.ts";
import { bootDevices, device } from "../../proxmox/configuration/settings.ts";
import { fileName } from "../../proxmox/volumes.ts";
import { useMachine } from "../context.ts";
import { configurationOf } from "../file.ts";
import { FoundArea, MarkOf, OptionGrid } from "../marks.tsx";
import { NumberRow, SwitchRow } from "../rows.tsx";
import { bootSequence } from "./boot.ts";
import { devices, startup } from "./entries.ts";
import styles from "./options.module.css";

/** When the machine starts and stops with its server, and what it starts from. */
export function StartupBlock() {
  const { machine } = useMachine(), rows = (
    <>
      <SwitchRow option={startup.start} />
      <NumberRow option={startup.order} placeholder="Indifférent" help="Les plus petits démarrent en premier et s’éteignent en dernier." />
      <NumberRow option={startup.pause} unit="s" placeholder="Aucune" />
      <NumberRow option={startup.shutdown} unit="s" placeholder="Par défaut" help="Ce qu’on lui laisse pour s’éteindre avant de lui couper le courant." />
    </>
  );
  return (
    <Block title="Démarrage">
      {machine.kind === "container" ? <OptionGrid>{rows}</OptionGrid> : (
        <div className={styles.halves}>
          <div>{rows}</div>
          <FoundArea options={[devices]}>
            {/* As high as a row, so that both columns stay in step. */}
            <div className={styles.caption} style={{ height: 44 }}>{devices.title}<MarkOf of={devices} /></div>
            <BootList />
          </FoundArea>
        </div>
      )}
    </Block>
  );
}

/** What the machine starts from, tried from top to bottom. Rows are dragged into place and switched on or off. */
function BootList() {
  const { file, state } = useMachine(), configuration = configurationOf(state), { tried, others } = bootSequence(configuration), write = (order: string[]) => file.set(bootDevices, order);
  const { grip, place, held } = useReorder(tried.length, (from, to) => write(moved(tried, from, to)));
  return (
    <div>
      {[...tried, ...others].map((slot, index) => {
        const isOn = index < tried.length, { icon, title, detail } = faceOf(slot, configuration);
        return (
          <div key={slot} data-row data-off={!isOn} data-held={held === index} className={styles.boot} style={place(index)}>
            <IconTile icon={icon} side={30} />
            <span>
              <b>{title}</b>
              <small>{detail}</small>
            </span>
            {isOn && tried.length > 1 && <button type="button" className={styles.grip} aria-label={`Déplacer ${title}`} title="Glisser pour changer l’ordre" {...grip(index)}><GripVertical size={16} strokeWidth={1.9} /></button>}
            {/* One that has just been switched on is tried last. */}
            <Switch label={`Démarrer depuis ${title}`} isOn={isOn} set={wanted => write(wanted ? [...tried, slot] : tried.filter(other => other !== slot))} />
          </div>
        );
      })}
    </div>
  );
}

/** What a device is called in the list. */
function faceOf(slot: string, configuration: Configuration): { icon: LucideIcon; title: string; detail: string } {
  const disk = diskIn(configuration, slot);
  if (disk?.use.is === "media") return { icon: Disc, title: `Lecteur ${slot}`, detail: disk.volume === "none" ? "Vide" : fileName(disk.volume) };
  if (disk) return { icon: HardDrive, title: `Disque ${slot}`, detail: [disk.size && amount(disk.size), storageOf(disk) && `sur ${storageOf(disk)}`].filter(Boolean).join(" ") };
  if (slot.startsWith("net")) return { icon: Network, title: `Carte réseau ${slot}`, detail: configuration.get(cardSettings.bridge(slot)) };
  return slot.startsWith("usb") ? { icon: Cable, title: `USB ${slot}`, detail: configuration.get(device.usb(slot)) } : { icon: Cpu, title: `PCI ${slot}`, detail: configuration.get(device.pci(slot)) };
}
