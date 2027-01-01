import { SquareSplitHorizontal } from "lucide-react";
import { useRef } from "react";
import { Segments } from "../../design/buttons.tsx";
import { Advanced, type Card, ChoiceCards, NumberField } from "../../design/controls.tsx";
import { Block } from "../../design/parts.tsx";
import { device, virtual } from "../../proxmox/configuration/settings.ts";
import { useMachine } from "../context.ts";
import { configurationOf, keptOf } from "../file.ts";
import { FoundArea, MarkOf, OptionGrid, OptionRow } from "../marks.tsx";
import { useSetting } from "../rows.tsx";
import { type DisplayKind, displays, hasSpice, kindOf, screensOf } from "./display.ts";
import { display as entries } from "./entries.ts";
import styles from "./hardware.module.css";
import { DisplayPicture } from "./pictures.tsx";

/** What draws the screen of a virtual machine. */
export function DisplayBlock() {
  const { file, state } = useMachine(), configuration = configurationOf(state), [display, setDisplay] = useSetting(virtual.display), [memory, setMemory] = useSetting(virtual.displayMemory), [clipboard, setClipboard] = useSetting(virtual.displayClipboard), current = kindOf(display), usual = current && displays[current].memory;
  /** The serial port that came with the choice of a terminal, and leaves with it. */
  const brought = useRef<string>(undefined);
  // The first serial port one can talk to, or the one to make.
  const port = configuration.slots("serial").find(slot => configuration.get(device.serialPort(slot)) === "socket") ?? configuration.freeSlot("serial", 4) ?? "serial0";
  const choose = (kind: DisplayKind) => {
    if (kind === current) return;
    const own = brought.current, kept = keptOf(state), isBack = kindOf(kept.get(virtual.display)) === kind, needsPort = kind === "serial" && !isBack && configuration.options[port] === undefined;
    file.edit(configuration => {
      const without = own && own !== kept.get(virtual.display) ? configuration.withOption(own, undefined) : configuration;
      // With the memory and the clipboard it had.
      if (isBack) return without.withOption("vga", kept.options.vga);
      const shown = without.with(virtual.display, kind === "serial" ? port : kind), plugged = needsPort ? shown.withOption(port, "socket") : shown;
      return displays[kind].memory === undefined ? plugged.with(virtual.displayMemory, null).with(virtual.displayClipboard, "") : plugged;
    });
    brought.current = needsPort ? port : undefined;
  };
  const card = (kind: DisplayKind): Card<DisplayKind> => ({ value: kind, title: displays[kind].title, help: displays[kind].help, picture: <DisplayPicture display={kind} {...(kind === "qxl" ? { screens: screensOf(display) } : {})} /> });
  return (
    <Block title={entries.display.title} count={<MarkOf of={entries.display} />}>
      <div className={styles.column} style={{ gap: 12 }}>
        <FoundArea options={[entries.display]}><ChoiceCards label={entries.display.title} narrowest={148} value={current} set={choose} cards={(["std", "virtio", "virtio-gl", "qxl", "serial", "none"] as const).map(card)} /></FoundArea>
        {usual !== undefined && (
          <OptionGrid>
            {current === "qxl" && <OptionRow option={{ ...entries.display, title: "Écrans", icon: SquareSplitHorizontal }} help="Pour Windows. Linux ajoute les autres écrans lui-même."><Segments label="Écrans" choices={["1", "2", "3", "4"].map(count => ({ value: count, title: count }))} value={String(screensOf(display))} choose={count => setDisplay(count === "1" ? "qxl" : `qxl${count}`)} /></OptionRow>}
            <OptionRow option={entries.memory}><NumberField label={entries.memory.title} value={memory} set={setMemory} unit="Mo" min={4} max={512} placeholder={`${usual}\u00A0Mo`} /></OptionRow>
            <OptionRow option={entries.clipboard} help="Celui de VNC demande les outils SPICE dans la machine, et empêche de la migrer en marche."><Segments label={entries.clipboard.title} choices={[{ value: "", title: hasSpice(display) ? "SPICE" : "Aucun" }, { value: "vnc", title: "VNC" }]} value={clipboard} choose={setClipboard} /></OptionRow>
          </OptionGrid>
        )}
        <Advanced><ChoiceCards label="Autres affichages" narrowest={148} value={current} set={choose} cards={(["vmware", "cirrus"] as const).map(card)} /></Advanced>
      </div>
    </Block>
  );
}
