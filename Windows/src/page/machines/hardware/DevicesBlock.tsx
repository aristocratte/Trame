import { ArrowRightToLine, CircuitBoard, Layers, Monitor, PencilOff, Plus, SlidersHorizontal, Tag, Usb, Users, X, Zap } from "lucide-react";
import { Fragment, useState } from "react";
import { Button, Segments } from "../../design/buttons.tsx";
import { Advanced, AnswerRow, CheckedField, IconButton, NumberField, Picker, Switch, Titled } from "../../design/controls.tsx";
import { NativeMenu, Sheet } from "../../design/overlays.tsx";
import { Block } from "../../design/parts.tsx";
import type { Setting } from "../../proxmox/configuration/configuration.ts";
import { device, virtual } from "../../proxmox/configuration/settings.ts";
import { useMachine } from "../context.ts";
import { configurationOf } from "../file.ts";
import { FoundArea } from "../marks.tsx";
import { useVersion } from "../rows.tsx";
import { ChoiceLines } from "./Choices.tsx";
import { type Device, devicesIn, deviceWords, freeDeviceSlot, hasAllFunctions, isSourceReady, mappingFlaw, readMode, rightWords, type Source, soundCards, sourceFlaw, sourceIn, usualDevice, watchdogActions, withoutFunction, withSource, writeMode } from "./devices.ts";
import { type DeviceKind, deviceKinds, devicesFor } from "./entries.ts";
import { Grid, PartRow, PartSwitch, pathFlaw, Toggles } from "./PartRow.tsx";
import { everythingIn, Part, plug, unplug } from "./part.ts";
import styles from "./hardware.module.css";

/** What is plugged into a machine besides its disks and its network cards. Most have nothing. */
export function DevicesBlock() {
  const { file, state, known, machine } = useMachine(), everything = everythingIn(state), devices = devicesIn(everything, machine.kind), display = configurationOf(state).get(virtual.display), isAtLeast = useVersion(), [opened, open] = useState<{ part: Part; kind: DeviceKind; isNew: boolean }>();
  const offered = devicesFor(machine.kind).filter(kind => kind !== "folder" || isAtLeast("8.4"));
  const add = (kind: DeviceKind) => {
    const slot = freeDeviceSlot(kind, everything), usual = usualDevice[kind];
    if (slot) open({ kind, isNew: true, part: usual === undefined ? new Part(slot) : Part.of(slot, usual) });
  };
  const menu = offered.map(kind => ({ title: `${deviceKinds[kind].title}…`, icon: deviceKinds[kind].icon, isOff: !freeDeviceSlot(kind, everything), help: freeDeviceSlot(kind, everything) ? undefined : "La machine en a déjà", choose: () => add(kind) }));
  const button = machine.kind === "container" ? <Button icon={Plus} onClick={() => add("node")}>Ajouter</Button> : <span style={{ anchorName: "--add-device" } as React.CSSProperties}><Button icon={Plus} popoverTarget="add-device">Ajouter</Button><NativeMenu id="add-device" anchor="--add-device" families={[menu]} /></span>;
  return (
    <Block title="Périphériques" count={devices.length || "Aucun"} actions={button}>
      {devices.length > 0 && (
        <FoundArea options={offered.map(kind => deviceKinds[kind].option)}>
          {devices.map(({ kind, slot }: Device) => {
            const isScreen = display === slot;
            return (
              <PartRow key={slot} slot={slot} icon={deviceKinds[kind].icon} {...deviceWords({ kind, slot }, everything, known.offers[machine.node])}>
                <IconButton icon={SlidersHorizontal} label="Options" onClick={() => open({ kind, isNew: false, part: new Part(slot, configurationOf(state)) })} />
                <IconButton icon={X} label={isScreen ? "Sert d’écran à la machine" : "Retirer"} disabled={isScreen} onClick={() => unplug(file, slot)} />
              </PartRow>
            );
          })}
        </FoundArea>
      )}
      {opened && <DeviceSheet {...opened} close={() => open(undefined)} />}
    </Block>
  );
}

type FormProps = { part: Part; set: (part: Part) => void };
type SheetProps = { part: Part; kind: DeviceKind; isNew: boolean; close: () => void };

function DeviceSheet(props: SheetProps) {
  switch (props.kind) {
    case "usb": case "pci": return <HostDeviceSheet {...props} kind={props.kind} />;
    case "serial": case "parallel": return <PortSheet {...props} />;
    case "node": return <NodeSheet {...props} />;
    default: return <SmallSheet {...props} />;
  }
}

/** What every window of a device has in common. */
function Framed({ kind, isNew, close, isReady = true, confirm, children }: Omit<SheetProps, "part"> & { isReady?: boolean; confirm: () => void; children: React.ReactNode }) {
  const { title, icon } = deviceKinds[kind];
  return <Sheet icon={icon} title={title} confirmation={isNew ? "Ajouter" : "Valider"} isReady={isReady} close={close} confirm={confirm}>{children}</Sheet>;
}

const claims: [title: string, setting: (slot: string) => Setting<string>][] = [["Fabricant annoncé", device.claimedVendor], ["Modèle annoncé", device.claimedDevice], ["Marque annoncée", device.claimedSubVendor], ["Modèle de la marque", device.claimedSubDevice]];

/** A device of the server handed to a virtual machine: one the server has, one typed, or a name known by the whole cluster. */
function HostDeviceSheet({ part: first, kind, isNew, close }: SheetProps & { kind: "usb" | "pci" }) {
  const { file, state, known, machine } = useMachine(), [part, set] = useState(first), [source, setSource] = useState<Source>(() => sourceIn(first)), offer = known.offers[machine.node], isQ35 = configurationOf(state).get(virtual.chipset).includes("q35"), own = { part, set };
  const devices = (kind === "usb" ? offer?.usbDevices : offer?.pciDevices) ?? [], { mode, identifier, mapping } = source, modes = [{ value: "server" as const, title: "Sur le serveur" }, { value: "mapping" as const, title: "Correspondance" }, ...(kind === "usb" ? [{ value: "spice" as const, title: "Par SPICE" }] : [])];
  const chosen = kind === "pci" && hasAllFunctions(identifier) ? (devices.find(({ id }) => withoutFunction(id) === identifier)?.id ?? identifier) : identifier, text = (title: string, setting: (slot: string) => Setting<string>, placeholder: string, more: { help?: string; flaw?: string | undefined } = {}) => <Titled key={title} title={title}><CheckedField label={title} title={more.help} value={part.get(setting)} set={text => set(part.with(setting, text))} placeholder={placeholder} flaw={more.flaw} /></Titled>;
  return (
    <Framed kind={kind} isNew={isNew} close={close} isReady={isSourceReady(source, kind)} confirm={() => plug(file, withSource(part, source))}>
      <div style={{ display: "flex" }}><Segments label="Périphérique" choices={modes} value={mode} choose={mode => setSource({ ...source, mode })} /></div>
      {mode === "server" && devices.length > 0 && <ChoiceLines label="Périphériques du serveur" lines={devices.map(({ id, name }) => ({ value: id, title: name, detail: id }))} value={chosen} set={identifier => setSource({ ...source, identifier })} />}
      {mode === "server" && <Titled title={kind === "usb" ? "Identifiant ou port" : "Adresse"}><CheckedField label="Identifiant" value={identifier} set={identifier => setSource({ ...source, identifier: identifier.trim() })} placeholder={kind === "usb" ? "046d:c52b" : "0000:01:00.0"} flaw={sourceFlaw(source, kind)} /></Titled>}
      {mode === "mapping" && <Titled title="Nom"><CheckedField label="Nom" title={"Mapping\u00A0: le nom donné au périphérique dans Centre de données, Correspondances."} value={mapping} set={mapping => setSource({ ...source, mapping })} placeholder="Nom de la correspondance" flaw={sourceFlaw(source, kind)} /></Titled>}
      {kind === "usb" ? <PartSwitch {...own} setting={device.isUSB3} icon={Usb} title="USB 3" /> : (
        <>
          <Toggles>
            {mode === "server" && <AnswerRow icon={Layers} title="Toutes ses fonctions" help={"All functions\u00A0: une carte graphique et sa sortie son, par exemple."}><Switch label="Toutes ses fonctions" isOn={hasAllFunctions(identifier)} disabled={!identifier} set={all => setSource({ ...source, identifier: withoutFunction(identifier) + (all ? "" : ".0") })} /></AnswerRow>}
            <PartSwitch {...own} setting={device.isPCIExpress} icon={Zap} title="PCI Express" isOff={!isQ35} help={isQ35 ? "" : "Avec le chipset q35"} />
            <PartSwitch {...own} setting={device.isMainGraphics} icon={Monitor} title="Écran principal" help={"Primary GPU\u00A0: l’écran de la machine sort de cette carte."} />
            <PartSwitch {...own} setting={device.exposesFirmware} icon={CircuitBoard} title="Montrer sa ROM" help="ROM-Bar" />
          </Toggles>
          <Advanced>
            <Grid>
              {text("Tranche de carte (mdev)", device.mediated, "nvidia-63", { help: "Mediated device\u00A0: une carte partagée entre plusieurs machines." })}
              {text("Fichier de ROM", device.firmwareFile, "vbios.bin", { help: "Dans /usr/share/kvm sur le serveur" })}
              {/* What the card says it is, for a system that only takes some. */}
              {claims.map(([title, setting]) => text(title, setting, "Celui de la carte", { flaw: !part.get(setting) || /^0x[\da-f]{4}$/i.test(part.get(setting)) ? undefined : "0x, puis quatre chiffres et lettres de a à f" }))}
            </Grid>
          </Advanced>
        </>
      )}
    </Framed>
  );
}

/** A serial or parallel port. A serial one can also end in a console of the server. */
function PortSheet({ part, kind, isNew, close }: SheetProps) {
  const { file } = useMachine(), port = part.text ?? "", [isConsole, setConsole] = useState(port === "socket"), [path, setPath] = useState(port === "socket" ? "" : port);
  // Proxmox takes no other for a parallel port.
  const flaw = pathFlaw(path, "/dev/") ?? (path && kind === "parallel" && !/^\/dev\/(parport|usb\/lp)\d+$/.test(path) ? "/dev/parport0 ou /dev/usb/lp0" : undefined);
  return (
    <Framed kind={kind} isNew={isNew} close={close} isReady={isConsole || (!!path && !flaw)} confirm={() => file.edit(configuration => configuration.withOption(part.slot, isConsole ? "socket" : path))}>
      {kind === "serial" && <div style={{ display: "flex" }} title="Une console s’ouvre avec qm terminal. Elle peut aussi servir d’écran."><Segments label="Port" choices={[{ value: "console", title: "Console du serveur" }, { value: "port", title: "Port du serveur" }]} value={isConsole ? "console" : "port"} choose={choice => setConsole(choice === "console")} /></div>}
      {!isConsole && <Titled title="Chemin"><CheckedField label="Chemin" value={path} set={setPath} placeholder={kind === "serial" ? "/dev/ttyS0" : "/dev/parport0"} flaw={flaw} /></Titled>}
    </Framed>
  );
}

const Choose = ({ part, set, title, setting, choices, help }: FormProps & { title: string; setting: (slot: string) => Setting<string>; choices: { value: string; title: string }[]; help?: string }) => (
  <Titled title={title}><div style={{ display: "flex" }} title={help}><Segments label={title} choices={choices} value={part.get(setting)} choose={value => set(part.with(setting, value))} /></div></Titled>
);

/** Those that only take a few answers. */
function SmallSheet({ part: first, kind, isNew, close }: SheetProps) {
  const { file, known, machine } = useMachine(), [part, set] = useState(first), isAtLeast = useVersion(), folders = known.offers[machine.node]?.sharedFolders ?? [], name = part.get(device.sharedFolder), own = { part, set };
  return (
    <Framed kind={kind} isNew={isNew} close={close} isReady={kind !== "folder" || (!!name && !mappingFlaw(name))} confirm={() => plug(file, part)}>
      {kind === "sound" && (
        <>
          <Choose {...own} title="Modèle" setting={() => device.soundCard} choices={soundCards} />
          <Choose {...own} title="Sortie" setting={() => device.soundOutput} choices={[{ value: "spice", title: "Par SPICE" }, { value: "none", title: "Aucune" }]} />
        </>
      )}
      {kind === "random" && (
        <>
          <Choose {...own} title="Source" setting={() => device.randomSource} choices={["/dev/urandom", "/dev/random", "/dev/hwrng"].map(path => ({ value: path, title: path }))} help="hwrng est le générateur du processeur ou de la carte mère du serveur, s’il en a un." />
          <Grid>
            <Titled title="Octets au plus"><NumberField label="Octets au plus" value={part.get(() => device.randomBytes)} set={bytes => set(part.with(() => device.randomBytes, bytes))} unit="o" placeholder="1024" width="100%" /></Titled>
            <Titled title="Toutes les"><NumberField label="Toutes les" value={part.get(() => device.randomPeriod)} set={period => set(part.with(() => device.randomPeriod, period))} unit="ms" min={1} placeholder="1000" width="100%" /></Titled>
          </Grid>
        </>
      )}
      {kind === "watchdog" && (
        <>
          <Titled title="Quand la machine ne répond plus"><Picker label="Quand la machine ne répond plus" value={part.get(() => device.watchdogAction) || "reset"} choices={watchdogActions} set={action => set(part.with(() => device.watchdogAction, action))} width={240} /></Titled>
          {!isAtLeast("9.2") && <Choose {...own} title="Modèle" setting={() => device.watchdogModel} choices={[{ value: "i6300esb", title: "Intel 6300ESB" }, { value: "ib700", title: "iBase 700" }]} />}
        </>
      )}
      {kind === "folder" && (
        <>
          {folders.length
            ? <ChoiceLines label="Dossier" lines={folders.map(folder => ({ value: folder, title: folder }))} value={name} set={folder => set(part.with(device.sharedFolder, folder))} />
            : <Titled title="Nom"><CheckedField label="Nom" title="Celui donné au dossier dans Centre de données, Correspondances." value={name} set={name => set(part.with(device.sharedFolder, name))} placeholder="media" flaw={mappingFlaw(name)} /></Titled>}
          <Choose {...own} title="Cache dans la machine" setting={device.sharedFolderCache} choices={[{ value: "auto", title: "Automatique" }, { value: "always", title: "Toujours" }, { value: "metadata", title: "Noms et tailles" }, { value: "never", title: "Jamais" }]} help="auto, always, metadata, never" />
          <Toggles>
            <PartSwitch {...own} setting={device.exposesAccessLists} icon={Users} title="Droits étendus" help="ACL POSIX" />
            {/* The first cannot do without the second. */}
            <AnswerRow icon={Tag} title="Attributs étendus" help="xattr"><Switch label="Attributs étendus" isOn={part.get(device.exposesAttributes) || part.get(device.exposesAccessLists)} disabled={part.get(device.exposesAccessLists)} set={isOn => set(part.with(device.exposesAttributes, isOn))} /></AnswerRow>
            <PartSwitch {...own} setting={device.bypassesCache} icon={ArrowRightToLine} title="Accès direct" help={"Direct IO\u00A0: respecte les programmes qui demandent à se passer du cache."} />
          </Toggles>
        </>
      )}
    </Framed>
  );
}

/** A device of the server that shows up in the `/dev` of a container, and who can use it there. */
function NodeSheet({ part: first, kind, isNew, close }: SheetProps) {
  const { file, state } = useMachine(), everything = everythingIn(state), [part, set] = useState(first), [path, setPath] = useState(first.get(device.path)), [rights, setRights] = useState(() => readMode(first.get(device.mode)));
  const other = devicesIn(everything, "container").find(({ slot }) => slot !== part.slot && everything.get(device.path(slot)) === path), flaw = path && other ? `Déjà donné par ${other.slot}` : pathFlaw(path, "/dev/");
  const holders: [title: string, number: ((slot: string) => Setting<number | null>) | undefined][] = [["Propriétaire", device.user], ["Groupe", device.group], ["Les autres", undefined]];
  return (
    <Framed kind={kind} isNew={isNew} close={close} isReady={!!path && !flaw} confirm={() => plug(file, part.with(device.path, path).with(device.mode, writeMode(rights)))}>
      <Titled title="Chemin"><CheckedField label="Chemin" value={path} set={setPath} placeholder="/dev/dri/renderD128" flaw={flaw} /></Titled>
      <div className={styles.limits} style={{ gridTemplateColumns: "auto 100px 1fr" }}>
        <span>Dans le conteneur</span><span>Numéro</span><span>Droits</span>
        {holders.map(([title, number], index) => (
          <Fragment key={title}>
            <b>{title}</b>
            {number ? <NumberField label={`Numéro, ${title.toLowerCase()}`} value={part.get(number)} set={value => set(part.with(number, value))} placeholder="0" width="100%" /> : <span />}
            <Picker label={`Droits, ${title.toLowerCase()}`} value={String(rights[index]! & 6)} choices={rightWords} set={right => setRights(rights.with(index, Number(right)) as typeof rights)} width={180} />
          </Fragment>
        ))}
      </div>
      <PartSwitch part={part} set={set} setting={device.deniesWriting} icon={PencilOff} title="Lecture seule" help={"Deny write\u00A0: personne ne peut y écrire depuis le conteneur, quels que soient les droits."} />
    </Framed>
  );
}
