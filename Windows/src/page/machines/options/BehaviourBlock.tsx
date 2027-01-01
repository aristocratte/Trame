import { Barcode } from "lucide-react";
import { useState } from "react";
import { Button, Segments } from "../../design/buttons.tsx";
import { Advanced, CheckedField, type Choice, Pair, Paragraph, Switch, TextField, Titled, Toggles } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { Block, StateText } from "../../design/parts.tsx";
import { diskStorages } from "../../proxmox/cluster.ts";
import type { Setting } from "../../proxmox/configuration/configuration.ts";
import { container, type Identity, identity, identityTexts, settings, virtual } from "../../proxmox/configuration/settings.ts";
import { rules } from "../../proxmox/typed.ts";
import { useMachine } from "../context.ts";
import { configurationOf, keptOf } from "../file.ts";
import { hasSpice } from "../hardware/display.ts";
import { FoundArea, MarkOf, OptionGrid, OptionRow, useWanted } from "../marks.tsx";
import type { Option } from "../option.ts";
import { Aside, CountRow, GuardedRow, PickerRow, SnippetRow, SwitchRow, TextRow, useSetting, useVersion } from "../rows.tsx";
import { advanced, behaviour, containerBehaviour, encryption, recent } from "./entries.ts";
import styles from "./options.module.css";

/** What the machine lets others do to it, and how it stands on its host. */
export const BehaviourBlock = ({ snippets }: { snippets: string[] }) => <Block title="Comportement"><div className={styles.stack}>{useMachine().machine.kind === "container" ? <OfContainer snippets={snippets} /> : <OfVirtualMachine snippets={snippets} />}</div></Block>;

function OfContainer({ snippets }: { snippets: string[] }) {
  const isRecent = useVersion()("9.1");
  return (
    <>
      <OptionGrid>
        <SwitchRow option={containerBehaviour.protection} help={"Protection\u00A0: Proxmox refuse de supprimer le conteneur et ses volumes."} />
        <SnippetRow option={containerBehaviour.hook} snippets={snippets} help="Un script de l’hôte, lancé à chaque étape de la vie du conteneur." />
        <SwitchRow option={containerBehaviour.log} />
        {/* Empty is the usual one: written out, it would come back as soon as it is erased. */}
        {isRecent && <TextRow option={recent.entryPoint} usual="/sbin/init" placeholder="/sbin/init" />}
      </OptionGrid>
      {isRecent && <EnvironmentEditor />}
    </>
  );
}

const readVariables = (text: string): string[] | undefined => {
  const lines = text.split(/\r?\n/).filter(Boolean);
  return lines.every(line => /^\w+=/.test(line)) ? lines : undefined;
};

/** Variables given to the first program of a container: `LANG=fr_FR.UTF-8`. Every line has to be right before any is written. */
function EnvironmentEditor() {
  const { state } = useMachine(), [written, set] = useSetting(container.environment), [draft, setDraft] = useState<{ text: string; given: string; round: number }>();
  const shown = draft && draft.given === written.join("\n") && draft.round === state.discards ? draft.text : written.join("\n"), isWrong = !readVariables(shown);
  const type = (text: string) => {
    const given = readVariables(text) ?? keptOf(state).get(container.environment);
    setDraft({ text, given: given.join("\n"), round: state.discards });
    set(given);
  };
  return (
    <FoundArea options={[recent.environment]}>
      <div className={styles.caption}>{recent.environment.title}<MarkOf of={recent.environment} /></div>
      <Paragraph isCode label={recent.environment.title} value={shown} set={type} placeholder="LANG=fr_FR.UTF-8" isRefused={isWrong} />
      {isWrong && <small role="alert" style={{ color: "var(--danger)" }}>Une variable par ligne, sous la forme NOM=valeur</small>}
    </FoundArea>
  );
}

/** The keyboards the console of Proxmox can imitate. */
export const keyboards: Choice[] = [
  { value: "", title: "Celui du client" }, { value: "fr", title: "Français" }, { value: "fr-be", title: "Français (Belgique)" }, { value: "fr-ca", title: "Français (Canada)" }, { value: "fr-ch", title: "Français (Suisse)" },
  { value: "de", title: "Allemand" }, { value: "de-ch", title: "Allemand (Suisse)" }, { value: "en-us", title: "Anglais (États-Unis)" }, { value: "en-gb", title: "Anglais (Royaume-Uni)" }, { value: "da", title: "Danois" },
  { value: "es", title: "Espagnol" }, { value: "fi", title: "Finnois" }, { value: "hu", title: "Hongrois" }, { value: "is", title: "Islandais" }, { value: "it", title: "Italien" }, { value: "ja", title: "Japonais" },
  { value: "lt", title: "Lituanien" }, { value: "mk", title: "Macédonien" }, { value: "nl", title: "Néerlandais" }, { value: "no", title: "Norvégien" }, { value: "pl", title: "Polonais" }, { value: "pt", title: "Portugais" },
  { value: "pt-br", title: "Portugais (Brésil)" }, { value: "sl", title: "Slovène" }, { value: "sv", title: "Suédois" }, { value: "tr", title: "Turc" },
];

function OfVirtualMachine({ snippets }: { snippets: string[] }) {
  const [clock, setClock] = useSetting(virtual.usesLocalTime);
  return (
    <>
      <OptionGrid>
        <SwitchRow option={behaviour.protection} help={"Protection\u00A0: Proxmox refuse de supprimer la machine et ses disques."} />
        <SwitchRow option={behaviour.reboot} help="Sans cela, la machine s’arrête au lieu de redémarrer." />
        <SwitchRow option={behaviour.tablet} help="Dans la console, la flèche suit exactement la souris." />
        <PickerRow option={behaviour.keyboard} choices={keyboards} help="Celui que la console imite." />
        <OptionRow option={behaviour.clock} help={"Auto\u00A0: l’heure locale pour Windows, l’heure universelle pour les autres."}>
          <Segments label={behaviour.clock.title} choices={[{ value: "auto", title: "Auto" }, { value: "local", title: "Locale" }, { value: "utc", title: "UTC" }]} value={clock === null ? "auto" : clock ? "local" : "utc"} choose={choice => setClock(choice === "auto" ? null : choice === "local")} />
        </OptionRow>
      </OptionGrid>
      <HotplugEditor />
      <AdvancedOptions snippets={snippets} />
    </>
  );
}

const pluggable = [{ value: "disk", title: "Disques" }, { value: "network", title: "Cartes réseau" }, { value: "usb", title: "USB" }, { value: "memory", title: "Mémoire" }, { value: "cpu", title: "Processeurs" }, { value: "cloudinit", title: "Cloud-init" }];

/** What may be added to a virtual machine while it runs. */
function HotplugEditor() {
  const [values, set] = useSetting(virtual.hotplug), [hasNUMA, setNUMA] = useSetting(virtual.hasNUMA);
  return (
    <FoundArea options={[behaviour.hotplug]}>
      <div className={styles.caption}>{behaviour.hotplug.title}<MarkOf of={behaviour.hotplug} /></div>
      <Toggles label={behaviour.hotplug.title} choices={pluggable} values={values} set={set} />
      {/* The machine would refuse to start. */}
      {values.includes("memory") && !hasNUMA && <div style={{ display: "flex", alignItems: "center", gap: 12, marginTop: 8 }}><StateText text="La mémoire à chaud a besoin de NUMA" tint="var(--warning)" /><Button onClick={() => setNUMA(true)}>Activer NUMA</Button></div>}
    </FoundArea>
  );
}

/** What almost nobody changes on a virtual machine. */
function AdvancedOptions({ snippets }: { snippets: string[] }) {
  const { file, state, cluster, machine } = useMachine(), configuration = configurationOf(state), get = <Value,>(setting: Setting<Value>) => configuration.get(setting), [isNaming, setNaming] = useState(false);
  const states = [{ value: "", title: "Automatique" }, ...diskStorages(cluster, machine).map(({ name }) => ({ value: name, title: name }))], label = get(identity), video = get(virtual.spiceVideoStreaming);
  // Named while the rest is folded away. An identity always has a UUID, which says nothing.
  const used: [Option<never>, boolean][] = ([
    [advanced.kvm, !get(virtual.usesKVM)], [advanced.acpi, !get(virtual.hasACPI)], [advanced.frozen, get(virtual.startsFrozen)], [advanced.start, get(virtual.clockStart) !== "now"], [advanced.drift, get(virtual.fixesTimeDrift)],
    [advanced.folders, get(virtual.sharesFoldersOverSpice)], [advanced.video, video !== "off"], [advanced.state, !!get(virtual.stateStorage)], [advanced.hook, !!get(settings.hookScript)], [advanced.identity, identityTexts.some(name => label[name])],
    [advanced.encryption, !!get(virtual.memoryEncryption) || !!get(virtual.intelMemoryEncryption)], [advanced.arguments, !!get(virtual.extraArguments)],
  ] as unknown as [Option<never>, boolean][]);
  /** Without a SPICE display it would do nothing. What is set already can still be taken back. */
  const overSpice = (isSet: boolean, control: React.ReactNode) => (isSet || hasSpice(get(virtual.display)) ? control : <Aside>Sans affichage SPICE</Aside>);
  return (
    <Advanced used={used.flatMap(([{ title }, isUsed]) => (isUsed ? [title] : []))} isWanted={useWanted(Object.values(advanced))}>
      <div>
        <OptionGrid>
          <SwitchRow option={advanced.kvm} help="Sans elle, le processeur est imité, et la machine devient très lente." />
          <SwitchRow option={advanced.acpi} help="Permet d’éteindre la machine proprement." />
          {/* Empty stands for the present, which Proxmox calls `now`. */}
          <GuardedRow option={advanced.start} rule={rules.moment} usual="now" placeholder="Maintenant" help="La date que donne son horloge à l’allumage." />
          <SwitchRow option={advanced.drift} help="Pour un vieux Windows dont l’horloge retarde." />
          <OptionRow option={advanced.folders} help="Demande spice-webdavd dans la machine.">{overSpice(get(virtual.sharesFoldersOverSpice), <Switch label={advanced.folders.title} isOn={get(virtual.sharesFoldersOverSpice)} set={isOn => file.set(virtual.sharesFoldersOverSpice, isOn)} />)}</OptionRow>
          <OptionRow option={advanced.video} help={"Compresse les vidéos\u00A0: plus fluide, moins net."}>{overSpice(video !== "off", <Segments label={advanced.video.title} choices={[{ value: "off", title: "Non" }, { value: "filter", title: "Filtrée" }, { value: "all", title: "Toute" }]} value={video} choose={choice => file.set(virtual.spiceVideoStreaming, choice)} />)}</OptionRow>
          <PickerRow option={advanced.state} choices={states} help="Où va sa mémoire quand elle est mise en veille prolongée, ou gardée dans un instantané." />
          <SnippetRow option={advanced.hook} snippets={snippets} help="Un script de l’hôte, lancé à chaque étape de la vie de la machine." />
          <SwitchRow option={advanced.frozen} help="Son processeur attend un ordre du moniteur de QEMU pour commencer." />
          <OptionRow option={advanced.identity} help={"SMBIOS\u00A0: ce que la machine lit sur l’étiquette de son ordinateur."}><Button onClick={() => setNaming(true)}>Modifier</Button></OptionRow>
          <MemoryEncryption />
        </OptionGrid>
        <OptionRow option={advanced.arguments} help="Ajoutés tels quels à la commande de la machine. Seul root peut les changer.">
          <TextField isCode label={advanced.arguments.title} value={get(virtual.extraArguments)} set={text => file.set(virtual.extraArguments, text)} placeholder="Aucun" style={{ width: "min(560px, 56vw)" }} />
        </OptionRow>
      </div>
      {isNaming && <IdentitySheet initial={label} close={() => setNaming(false)} confirm={wanted => file.set(identity, wanted)} />}
    </Advanced>
  );
}

const labels: Record<(typeof identityTexts)[number], [title: string, usual: string]> = { manufacturer: ["Fabricant", "QEMU"], product: ["Produit", "Standard PC"], version: ["Version", "Vide"], serial: ["Numéro de série", "Vide"], sku: ["Référence (SKU)", "Vide"], family: ["Famille", "Vide"] };

/** The label under the computer a virtual machine believes it is. */
function IdentitySheet({ initial, close, confirm }: { initial: Identity; close: () => void; confirm: (identity: Identity) => void }) {
  const [label, setLabel] = useState(initial), isIdentifier = !label.uuid || rules.uuid.read(label.uuid) !== undefined;
  return (
    <Sheet icon={Barcode} title="Identité du matériel" confirmation="Valider" isReady={isIdentifier} close={close} confirm={() => confirm({ ...label, uuid: rules.uuid.read(label.uuid) ?? "" })}>
      <Titled title="UUID">
        <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) auto", gap: 8, alignItems: "start" }}>
          <CheckedField isCode label="UUID" value={label.uuid} set={uuid => setLabel({ ...label, uuid })} placeholder="Vide" flaw={isIdentifier ? undefined : rules.uuid.flaw} />
          <Button onClick={() => setLabel({ ...label, uuid: crypto.randomUUID() })}>Nouvel UUID</Button>
        </div>
      </Titled>
      {[0, 2, 4].map(at => (
        <Pair key={at}>
          {identityTexts.slice(at, at + 2).map(name => <Titled key={name} title={labels[name][0]}><TextField label={labels[name][0]} value={label[name]} set={text => setLabel({ ...label, [name]: text })} placeholder={labels[name][1]} /></Titled>)}
        </Pair>
      ))}
    </Sheet>
  );
}

/** Hides the memory of the machine from its own host, on the processors that can. */
function MemoryEncryption() {
  const { file, state, known, machine } = useMachine(), [amd] = useSetting(virtual.memoryEncryption), [intel] = useSetting(virtual.intelMemoryEncryption), [proves] = useSetting(virtual.provesEncryption), isRecent = useVersion()("9.1");
  // What the processor of the host can do, and what is set already.
  const model = known.hosts[machine.node]?.processor.name ?? "", isAMD = model.includes("EPYC") || !!amd, isIntel = (model.includes("Xeon") && isRecent) || !!intel;
  const choices = [{ value: "", title: "Non" }, ...(isAMD ? [{ value: "std", title: "AMD SEV" }, { value: "es", title: "AMD SEV-ES" }, { value: "snp", title: "AMD SEV-SNP" }] : []), ...(isIntel ? [{ value: "tdx", title: "Intel TDX" }] : [])];
  // One or the other, never both.
  const choose = (kind: string) => file.edit(configuration => configuration.with(virtual.memoryEncryption, kind === "tdx" ? "" : kind).with(virtual.intelMemoryEncryption, kind === "tdx" ? kind : ""));
  // Each brand has its option. The row carries the mark of the one that moves.
  const option = encryption.intel.setting.option in state.edits ? encryption.intel : advanced.encryption;
  return (
    <>
      <OptionRow option={option} help={choices.length > 1 ? "L’hôte lui-même ne peut plus lire la mémoire de la machine." : "Demande un AMD EPYC, ou un Xeon récent avec Proxmox VE 9.1."}>
        {choices.length > 1 ? <Segments label={option.title} choices={choices} value={amd || intel} choose={choose} /> : <Aside>Pas avec ce processeur</Aside>}
      </OptionRow>
      {amd && (
        <>
          <SwitchRow option={encryption.debugging} />
          <SwitchRow option={amd === "snp" ? encryption.threads : encryption.sharing} />
          <SwitchRow option={encryption.kernel} />
        </>
      )}
      {intel && <SwitchRow option={encryption.proof} help="La machine peut prouver à quelqu’un d’autre qu’elle est bien chiffrée." />}
      {intel && proves && (
        <>
          <CountRow option={encryption.service} usual={2} min={2} max={2 ** 32 - 1} help={"Vsock CID\u00A0: 2 est l’hôte."} />
          <CountRow option={encryption.port} usual={4050} min={1} max={2 ** 32 - 1} />
        </>
      )}
    </>
  );
}
