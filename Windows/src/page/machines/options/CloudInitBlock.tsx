import { Check, FileText, RefreshCw } from "lucide-react";
import { type ReactNode, useEffect, useState } from "react";
import { Button, Segments } from "../../design/buttons.tsx";
import { Advanced, CheckedField, Picker } from "../../design/controls.tsx";
import { Block, Explanation, ListRow } from "../../design/parts.tsx";
import { pathOf } from "../../proxmox/calls.ts";
import { diskStorages, type Machine } from "../../proxmox/cluster.ts";
import { cardSettings, cardsOf } from "../../proxmox/configuration/cards.ts";
import type { Configuration, Setting } from "../../proxmox/configuration/configuration.ts";
import { disksOf, isCloudInit } from "../../proxmox/configuration/disks.ts";
import { Fields } from "../../proxmox/configuration/fields.ts";
import { cloudInit } from "../../proxmox/configuration/settings.ts";
import { addressFlaw, hostFlaw, type IPVersion, isDistant, networkOf } from "../../proxmox/typed.ts";
import { fileName } from "../../proxmox/volumes.ts";
import { attempt } from "../../servers/link.ts";
import { explain } from "../../servers/refusal.ts";
import { useMachine } from "../context.ts";
import { configurationOf, keptOf, valueOf } from "../file.ts";
import { MarkOf, OptionGrid, OptionRow, useWanted } from "../marks.tsx";
import { type Option, option } from "../option.ts";
import { PickerRow, SnippetRow, SwitchRow, snippetStorage, TextRow, useSetting } from "../rows.tsx";
import { NameServiceRows } from "./ContainerBlocks.tsx";
import { account, address6Of, addressOf, image } from "./entries.ts";
import { KeyList } from "./KeyList.tsx";
import styles from "./options.module.css";

/** What cloud-init tells the machine comes in four parts. Each can be a file of the host instead of what Proxmox writes. @property effect what such a file does to the settings on the page */
const parts = {
  user: { title: "Fichier user", effect: "remplace l’utilisateur, le mot de passe, les clés SSH et la mise à jour" },
  network: { title: "Fichier network", effect: "remplace les adresses et les DNS" },
  meta: { title: "Fichier meta", effect: "remplace l’identité que Proxmox donne à la machine" },
  vendor: { title: "Fichier vendor", effect: "complète ce que Proxmox écrit" },
};
type Part = keyof typeof parts;
const allParts = Object.keys(parts) as Part[];
/** `local:snippets/user.yaml`. Empty when Proxmox writes this part itself. */
const fileFor = (part: Part): Setting<string> => ({
  id: `cicustom.${part}`, option: "cicustom",
  read: ({ options }) => Fields.read(options.cicustom).get(part) ?? "",
  write: (configuration, volume) => configuration.edit("cicustom", fields => fields.with(part, volume || undefined)),
});

/** What cloud-init sets up inside a virtual machine when it starts: who may enter, and how it is reached. */
export function CloudInitBlock({ snippets }: { snippets: string[] }) {
  const { file, state } = useMachine(), configuration = configurationOf(state), isWanted = useWanted([image.format, image.files]);
  if (!disksOf(configuration).some(isCloudInit)) return <Block title="Cloud-init" actions={<MissingDrive />}>{null}</Block>;
  const used = (part: Part) => configuration.get(fileFor(part));
  return (
    // There is no image yet for a machine that is still to be made.
    <Block title="Cloud-init" count={<MarkOf of={image.files} />} actions={!file.isPlan && <Refresh />}>
      <div className={styles.stack}>
        {allParts.filter(used).map(part => (
          <ListRow key={part} icon={FileText} title={fileName(used(part))} detail={`Sur ${snippetStorage(used(part))}, ${parts[part].effect}`}>
            <Button title="Revenir à ce que Proxmox écrit lui-même" onClick={() => file.set(fileFor(part), "")}>Retirer</Button>
          </ListRow>
        ))}
        {!used("user") && <Account />}
        {!used("network") && <Addresses configuration={configuration} />}
        <Advanced used={configuration.get(cloudInit.format) ? [image.format.title] : []} isWanted={isWanted}>
          <OptionGrid>
            {allParts.map(part => <SnippetRow key={part} option={option(fileFor(part), parts[part].title, FileText)} snippets={snippets} help={`Un extrait de l’hôte qui ${parts[part].effect}.`} />)}
            <PickerRow option={image.format} choices={[{ value: "", title: "Selon le système" }, { value: "nocloud", title: "NoCloud" }, { value: "configdrive2", title: "ConfigDrive 2" }, { value: "opennebula", title: "OpenNebula" }]} />
          </OptionGrid>
        </Advanced>
      </div>
    </Block>
  );
}

function Account() {
  const { state } = useMachine(), [keys, setKeys] = useSetting(cloudInit.keys);
  return (
    <div className={styles.halves}>
      <div>
        <TextRow option={account.user} placeholder="Celui de l’image" />
        {/* One that is half typed goes when everything is put back. */}
        <KeyList key={state.discards} option={account.keys} keys={keys} set={setKeys} />
      </div>
      <div>
        {/* Holds stars when there is one. Typing starts a new one. */}
        <TextRow option={account.password} type="password" placeholder="Aucun" />
        <SwitchRow option={account.upgrade} />
      </div>
    </div>
  );
}

function Addresses({ configuration }: { configuration: Configuration }) {
  const { known, machine } = useMachine();
  return (
    <div>
      {/* For the machine as a whole, so ahead of the first card. */}
      <OptionGrid><NameServiceRows /></OptionGrid>
      {cardsOf(configuration, "virtualMachine").map(({ slot, bridge }) => (
        <div key={slot}>
          {/* Its rows only speak for the address: the gateway may be all that changed. */}
          <div className={styles.card}><b>{`Carte ${slot}`}</b><span>{bridge || "Débranchée"}</span><MarkOf of={`ipconfig${slot.slice(3)}`} /></div>
          <div className={styles.halves} style={{ rowGap: 2 }}>
            <div><AddressRow option={addressOf(slot)} version={4} slot={slot} kind="virtualMachine" neighbour={known.offers[machine.node]?.bridges.find(({ name }) => name === bridge)?.address} /></div>
            <div><AddressRow option={address6Of(slot)} version={6} slot={slot} kind="virtualMachine" /></div>
          </div>
        </div>
      ))}
    </div>
  );
}

type Mode = "dhcp" | "auto" | "fixed" | "none";
const modeOf = (address: string): Mode => (address === "dhcp" || address === "auto" ? address : address === "" || address === "manual" ? "none" : "fixed");
export const addressSettings = (version: IPVersion, slot: string, kind: Machine["kind"]) =>
  version === 4 ? { address: cardSettings.address(slot, kind), gateway: cardSettings.gateway(slot, kind) } : { address: cardSettings.address6(slot, kind), gateway: cardSettings.gateway6(slot, kind) };

/** `192.168.1.5/24` on a bridge that is `192.168.1.125/24`. */
export const exampleFor = (version: IPVersion, neighbour: string | undefined): string =>
  version === 6 ? "2001:db8::5/64" : neighbour && networkOf(neighbour) ? neighbour.replace(/\.\d+\//, ".5/") : "192.168.1.5/24";

/** Where a card gets its address from, and the address itself when it is fixed. @param neighbour that of the bridge, whose network the address most likely belongs to */
export function AddressRow({ option, version, slot, kind, neighbour }: { option: Option<string>; version: IPVersion; slot: string; kind: Machine["kind"]; neighbour?: string | undefined }) {
  const { file, state } = useMachine(), settings = addressSettings(version, slot, kind), now = pairIn(configurationOf(state)), kept = pairIn(keptOf(state));
  /** A fixed address on its way: written once it makes sense, and not before. */
  const [draft, setDraft] = useState<{ address: string; gateway: string; round: number }>(), typing = draft?.round === state.discards ? draft : undefined, shown = typing ?? now, mode: Mode = typing ? "fixed" : modeOf(now.address);
  function pairIn(configuration: Configuration) {
    return { address: configuration.get(settings.address), gateway: configuration.get(settings.gateway) };
  }
  // Proxmox refuses a gateway without a fixed address.
  const write = (address: string, gateway = "") => file.edit(configuration => configuration.with(settings.address, address).with(settings.gateway, gateway));
  const choose = (wanted: Mode) => {
    setDraft(undefined);
    if (wanted !== "fixed") return write(wanted === "none" ? "" : wanted);
    // Back to the one the server knows, or an empty one to fill.
    if (modeOf(kept.address) === "fixed") write(kept.address, kept.gateway);
    else setDraft({ address: "", gateway: "", round: state.discards });
  };
  const type = (news: { address?: string; gateway?: string }) => {
    const next = { address: shown.address, gateway: shown.gateway, ...news }, isWhole = !!next.address && !addressFlaw(version, next.address) && !hostFlaw(version, next.gateway);
    setDraft(isWhole ? undefined : { ...next, round: state.discards });
    if (isWhole) write(next.address, next.gateway);
    else write(kept.address, kept.gateway);
  };
  return (
    <>
      <OptionRow option={option}>
        <Segments label={option.title} choices={[{ value: "dhcp", title: "DHCP" }, ...(version === 6 ? [{ value: "auto" as const, title: "SLAAC" }] : []), { value: "fixed", title: "Fixe" }, { value: "none", title: "Aucune" }]} value={mode} choose={choose} />
      </OptionRow>
      {mode === "fixed" && <FixedAddress version={version} address={shown.address} gateway={shown.gateway} set={type} example={exampleFor(version, neighbour)} />}
    </>
  );
}

/** An address and its way out of the network. */
export const FixedAddress = ({ version, address, gateway, set, example }: { version: IPVersion; address: string; gateway: string; set: (news: { address?: string; gateway?: string }) => void; example: string }) => (
  <div className={styles.fixed} data-unfinished={!address || !!addressFlaw(version, address)}>
    <CheckedField label="Adresse et masque" value={address} set={text => set({ address: text.trim() })} placeholder={example} flaw={addressFlaw(version, address)} autoFocus={!address} />
    <CheckedField label="Passerelle" value={gateway} set={text => set({ gateway: text.trim() })} placeholder="Passerelle" flaw={hostFlaw(version, gateway)} />
    {version === 4 && isDistant(address, gateway) && <small>La passerelle est hors du réseau de cette adresse</small>}
  </div>
);

/** Offers the drive cloud-init needs. */
function MissingDrive(): ReactNode {
  const { file, state, cluster, machine } = useMachine(), storages = diskStorages(cluster, machine).map(({ name }) => name), [chosen, setChosen] = useState<string>(), storage = chosen ?? storages[0], configuration = configurationOf(state);
  // Taken out, it stays with the running machine until it restarts, and cannot be made again beside it.
  const current = valueOf(state.setup)?.current, leaving = current && disksOf(current).find(isCloudInit);
  if (leaving) return <Button title="Il est encore là jusqu’au prochain démarrage, et ne peut pas être refait à côté." onClick={() => file.edit(configuration => configuration.withOption(leaving.slot, current.options[leaving.slot]))}>Garder le lecteur</Button>;
  // Where Proxmox itself would put it, then wherever there is room.
  const slot = configuration.options.ide2 === undefined ? "ide2" : (configuration.freeSlot("ide", 4) ?? configuration.freeSlot("sata", 6));
  if (!storage || !slot) return null;
  return (
    <div style={{ display: "flex", gap: 8 }}>
      <Picker label="Stockage du lecteur" value={storage} set={setChosen} choices={storages.map(name => ({ value: name, title: name }))} />
      <Button onClick={() => file.edit(configuration => configuration.withOption(slot, `${storage}:cloudinit`))}>Ajouter le lecteur</Button>
    </div>
  );
}

/** Writes the drive again, so that the machine finds its new settings at the next start. */
function Refresh() {
  const { session, machine, file, state } = useMachine(), [phase, setPhase] = useState<"ready" | "working" | "done">("ready"), [failure, setFailure] = useState<string>(), isEdited = Object.keys(state.edits).length > 0;
  useEffect(() => {
    if (phase !== "done") return;
    const timer = setTimeout(() => setPhase("ready"), 2_000);
    return () => clearTimeout(timer);
  }, [phase]);
  const refresh = async () => {
    setPhase("working");
    const answer = await attempt(() => session.link.send("PUT", [...pathOf(machine), "cloudinit"]));
    setFailure("refusal" in answer ? explain(answer.refusal) : undefined);
    setPhase("refusal" in answer ? "ready" : "done");
    await file.load(session.link, machine, session.storagesFor(machine.node, "backup"));
  };
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
      {failure && <Explanation>{failure}</Explanation>}
      {/* Only what the server knows goes into the image. */}
      <Button icon={phase === "done" ? Check : RefreshCw} disabled={phase === "working" || isEdited} title={isEdited ? "Les modifications sont à appliquer d’abord" : "Réécrire le lecteur cloud-init avec les réglages actuels"} onClick={() => void refresh()}>{phase === "done" ? "Image régénérée" : "Régénérer l’image"}</Button>
    </div>
  );
}
