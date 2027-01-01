import { Segments } from "../../design/buttons.tsx";
import { type Choice, ChoiceCards } from "../../design/controls.tsx";
import { Block } from "../../design/parts.tsx";
import { settings, virtual } from "../../proxmox/configuration/settings.ts";
import { rules } from "../../proxmox/typed.ts";
import { useMachine } from "../context.ts";
import { keptOf } from "../file.ts";
import { FoundArea, MarkOf, OptionGrid, OptionRow } from "../marks.tsx";
import { GuardedRow, PickerRow, SwitchRow, useSetting, useVersion } from "../rows.tsx";
import { virtualSystems } from "../words.ts";
import { clockOnResume, system } from "./entries.ts";
import styles from "./options.module.css";
import { type SystemFamily, SystemPicture } from "./pictures.tsx";

/** The systems of a virtual machine by the few kinds people think of. Each holds the versions Proxmox tells apart, newest first. */
const families: Record<SystemFamily, { title: string; versions: Choice[] }> = {
  linux: { title: "Linux", versions: [{ value: "l26", title: "2.6 et suivants" }, { value: "l24", title: "2.4" }] },
  windows: { title: "Windows", versions: virtualSystems.filter(({ value }) => value.startsWith("w")) },
  solaris: { title: "Solaris", versions: virtualSystems.filter(({ value }) => value === "solaris") },
  other: { title: "Autre", versions: virtualSystems.filter(({ value }) => value === "other") },
};
const kinds = Object.keys(families) as SystemFamily[];
/** One that nobody here knows is something else. */
const familyOf = (version: string): SystemFamily => kinds.find(family => families[family].versions.some(({ value }) => value === version)) ?? "other";

/** What runs inside a virtual machine, and how Proxmox talks to it. */
export function SystemBlock() {
  const { state } = useMachine(), [version, setVersion] = useSetting(settings.system), [hasAgent] = useSetting(virtual.usesGuestAgent), [channel, setChannel] = useSetting(virtual.guestAgentChannel), isAtLeast = useVersion();
  const family = familyOf(version), { versions } = families[family];
  const choose = (wanted: SystemFamily) => {
    // Back to the version it had, when it is one of these.
    const kept = keptOf(state).get(settings.system);
    if (wanted !== family) setVersion(familyOf(kept) === wanted ? kept : (families[wanted].versions[0]?.value ?? "other"));
  };
  return (
    <Block title={system.system.title} count={<MarkOf of={system.system} />}>
      <div className={styles.stack}>
        <FoundArea options={[system.system]}>
          <ChoiceCards label={system.system.title} narrowest={152} value={family} set={choose} cards={kinds.map(family => ({ value: family, title: families[family].title, picture: <SystemPicture family={family} /> }))} />
        </FoundArea>
        <OptionGrid>
          <GuardedRow option={system.name} rule={rules.hostName} />
          {versions.length > 1 && <PickerRow option={{ ...system.system, title: family === "linux" ? "Noyau" : "Version" }} choices={versions} />}
          <SwitchRow option={system.agent} help="Un petit programme dans la machine : il donne ses adresses, l’éteint proprement et prépare ses sauvegardes." />
          {hasAgent && (
            <>
              <SwitchRow option={system.freeze} help="La copie est alors cohérente, même prise en marche." />
              <SwitchRow option={system.trim} help="Rend au stockage ce qui est vide, après le déplacement d’un disque ou une migration." />
              {isAtLeast("9.3") && <SwitchRow option={clockOnResume} />}
              <OptionRow option={system.channel} help="ISA pour un système sans pilote VirtIO.">
                <Segments label={system.channel.title} choices={[{ value: "virtio", title: "VirtIO" }, { value: "isa", title: "ISA" }]} value={channel} choose={setChannel} />
              </OptionRow>
            </>
          )}
        </OptionGrid>
      </div>
    </Block>
  );
}
