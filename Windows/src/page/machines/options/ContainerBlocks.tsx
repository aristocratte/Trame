import { ChoiceCards, Picker, Steps, Switch, Toggles } from "../../design/controls.tsx";
import { Block } from "../../design/parts.tsx";
import { container } from "../../proxmox/configuration/settings.ts";
import { rules } from "../../proxmox/typed.ts";
import { useMachine } from "../context.ts";
import { FoundArea, MarkOf, OptionGrid, OptionRow } from "../marks.tsx";
import { Aside, GuardedRow, PickerRow, SwitchRow, useSetting } from "../rows.tsx";
import { containerSystems } from "../words.ts";
import { consoles, inside, names, rights } from "./entries.ts";
import styles from "./options.module.css";
import { ConsolePicture } from "./pictures.tsx";

/** What a container is, and what Proxmox writes inside it. */
export function ContainerSystemBlock() {
  const { machine } = useMachine(), [architecture] = useSetting(container.architecture);
  return (
    <Block title="Système">
      <OptionGrid>
        <GuardedRow option={inside.name} rule={rules.hostName} placeholder={`CT${machine.id}`} />
        <PickerRow option={inside.system} choices={containerSystems} help="Dit à Proxmox comment écrire le réseau et le nom dans le conteneur. Ne change pas ce qui est installé." />
        <NameServiceRows />
        <OptionRow option={inside.timezone}><TimezoneField /></OptionRow>
        <OptionRow option={inside.architecture} help="Choisie pour de bon à la création."><Aside>{architecture}</Aside></OptionRow>
      </OptionGrid>
    </Block>
  );
}

/** Where the machine looks up names. A container is told by Proxmox, a virtual machine by cloud-init. */
export const NameServiceRows = () => (
  <>
    <GuardedRow option={names.servers} rule={rules.addresses} placeholder="Ceux de l’hôte" />
    <GuardedRow option={names.domain} rule={rules.domains} placeholder="Celui de l’hôte" />
  </>
);

const regions: Record<string, string> = { Africa: "Afrique", America: "Amérique", Antarctica: "Antarctique", Arctic: "Arctique", Asia: "Asie", Atlantic: "Atlantique", Australia: "Australie", Europe: "Europe", Indian: "Océan Indien", Pacific: "Pacifique" };
/** The zones of each part of the world. Those that belong nowhere, like `GMT`, are not names Proxmox takes. */
const zones = Object.entries(Object.groupBy(Intl.supportedValuesOf("timeZone").filter(zone => zone.includes("/")), zone => zone.split("/")[0]!))
  .map(([region, zones = []]) => ({ title: regions[region] ?? region, choices: zones.map(zone => ({ value: zone, title: zone.split("/").slice(1).join(", ").replaceAll("_", " ") })) }))
  .sort((a, b) => a.title.localeCompare(b.title, "fr"));
const here = Intl.DateTimeFormat().resolvedOptions().timeZone;

/** `Europe/Paris`, found by region: there are four hundred of them. Empty is whatever the container has inside, `host` that of its host. */
export const TimezonePicker = ({ value, set }: { value: string; set: (zone: string) => void }) => (
  <Picker label="Fuseau horaire" value={value} set={set} width={172} choices={[]} groups={[{ title: "Courants", choices: [{ value: "", title: "Inchangé" }, { value: "host", title: "Celui de l’hôte" }, { value: here, title: here }] }, ...zones.map(({ title, choices }) => ({ title, choices: choices.filter(({ value }) => value !== here) }))]} />
);
function TimezoneField() {
  const [zone, set] = useSetting(container.timezone);
  return <TimezonePicker value={zone} set={set} />;
}

/** What a container may do that is usually left to the host. */
export function ContainerRightsBlock() {
  const [isUnprivileged] = useSetting(container.isUnprivileged), [hasKeyctl, setKeyctl] = useSetting(container.allowsKeyctl), [mounts, setMounts] = useSetting(container.mountableSystems);
  return (
    <Block title="Droits">
      <OptionGrid>
        <SwitchRow option={rights.nesting} help={"Nesting\u00A0: pour Docker, et pour les systèmes récents qui isolent leurs services."} />
        <OptionRow option={rights.keyctl} help={"Keyctl\u00A0: demandé par Docker."}>{isUnprivileged ? <Switch label={rights.keyctl.title} isOn={hasKeyctl} set={setKeyctl} /> : <Aside>Déjà permis</Aside>}</OptionRow>
        <SwitchRow option={rights.fuse} help="Peut bloquer le conteneur quand il est figé pour une sauvegarde." />
        <SwitchRow option={rights.nodes} help={"Mknod\u00A0: expérimental, avec un noyau 5.3 ou plus récent."} />
        <OptionRow option={rights.mounts} help="NFS et SMB (CIFS). Un serveur de fichiers qui ne répond plus peut alors bloquer l’hôte.">
          {/* One that has some already must be able to lose them. */}
          {isUnprivileged && !mounts.length ? <Aside>Privilégiés seulement</Aside> : <Toggles label={rights.mounts.title} choices={[{ value: "nfs", title: "NFS" }, { value: "cifs", title: "SMB" }]} values={mounts} set={setMounts} />}
        </OptionRow>
        <OptionRow option={rights.privilege} help="Choisi pour de bon à la création. Dans un conteneur privilégié, root est aussi root sur l’hôte."><Aside tint={isUnprivileged ? "var(--secondary)" : "var(--warning)"}>{isUnprivileged ? "Non" : "Oui"}</Aside></OptionRow>
      </OptionGrid>
    </Block>
  );
}

const modes = [
  { value: "tty", title: "Terminal", help: "Un des terminaux du conteneur, où l’on s’identifie.", picture: <ConsolePicture mode="tty" /> },
  { value: "console", title: "Console", help: "La console du système, avec les messages de son démarrage.", picture: <ConsolePicture mode="console" /> },
  { value: "shell", title: "Shell", help: "Directement une ligne de commande, en root et sans mot de passe.", picture: <ConsolePicture mode="shell" /> },
];

/** Where one lands when the console of a container opens. */
export function ContainerConsoleBlock() {
  const [mode, setMode] = useSetting(container.consoleMode), [count, setCount] = useSetting(container.terminalCount);
  return (
    <Block title={consoles.mode.title} count={<MarkOf of={consoles.mode} />}>
      <div className={styles.stack}>
        <FoundArea options={[consoles.mode]}><ChoiceCards label={consoles.mode.title} narrowest={152} cards={modes} value={mode} set={setMode} /></FoundArea>
        <OptionGrid>
          <OptionRow option={consoles.terminals}><span className={styles.count}>{count}<Steps label={consoles.terminals.title} value={count} set={setCount} min={0} max={6} /></span></OptionRow>
          <SwitchRow option={consoles.device} help="Donne au conteneur /dev/console, où le système écrit ses messages." />
        </OptionGrid>
      </div>
    </Block>
  );
}
