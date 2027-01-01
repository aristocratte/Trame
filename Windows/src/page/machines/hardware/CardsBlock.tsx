import { Cable, CircleMinus, Copy, Network, Plus, Server, Shield, SlidersHorizontal, Unplug, X } from "lucide-react";
import { useState } from "react";
import { Button, Segments } from "../../design/buttons.tsx";
import { Advanced, AnswerRow, CheckedField, ChoiceCards, IconButton, NumberField, Pair, Picker, Switch, TextField, Titled } from "../../design/controls.tsx";
import { MoreMenu, Sheet } from "../../design/overlays.tsx";
import { Block } from "../../design/parts.tsx";
import type { Machine } from "../../proxmox/cluster.ts";
import { type Card, cardSettings, cardsOf } from "../../proxmox/configuration/cards.ts";
import type { Bridge } from "../../proxmox/offer.ts";
import { addressFlaw, hostFlaw, type IPVersion } from "../../proxmox/typed.ts";
import { withDe } from "../../words/french.ts";
import { machineIcon } from "../../words/machines.ts";
import { useMachine } from "../context.ts";
import { configurationOf } from "../file.ts";
import { FoundArea } from "../marks.tsx";
import { addressSettings, exampleFor, FixedAddress } from "../options/CloudInitBlock.tsx";
import { useSetting, useVersion } from "../rows.tsx";
import { CopyText } from "../summary/MachineSummary.tsx";
import { addressWords, cardFacts, cardModels, cardNameFlaw, hardwareAddressFlaw, newCard, tidyHardwareAddress, tidyVLANs, vlansFlaw } from "./cards.ts";
import { cards as entry } from "./entries.ts";
import styles from "./hardware.module.css";
import { InOneRow, PartRow, PartSwitch, Toggles } from "./PartRow.tsx";
import { everythingIn, Part, plug, presenceOf, unplug } from "./part.ts";
import { BridgePicture } from "./pictures.tsx";

/** The network cards of a machine. */
export function CardsBlock() {
  const { state, machine } = useMachine(), cards = cardsOf(everythingIn(state), machine.kind), [opened, open] = useState<{ slot?: string }>();
  return (
    <Block title="Réseau" count={cards.length || "Aucune carte"} actions={<Button icon={Plus} onClick={() => open({})}>Ajouter</Button>}>
      {cards.length > 0 && <FoundArea options={[entry]}><div className={styles.cards}>{cards.map(card => <CardRow key={card.slot} card={card} isOnly={cards.length === 1} open={() => open({ slot: card.slot })} />)}</div></FoundArea>}
      {opened && <CardSheet slot={opened.slot} close={() => open(undefined)} />}
    </Block>
  );
}

/** @param isOnly the addresses of a machine say nothing of the card each belongs to */
function CardRow({ card, isOnly, open }: { card: Card; isOnly: boolean; open: () => void }) {
  const { file, state, known, machine } = useMachine(), { slot, hardwareAddress, isUnplugged } = card, everything = everythingIn(state), { title, facts } = cardFacts(card, machine.kind, everything), address = addressWords(card, machine.kind, everything, isOnly ? (known.addresses[machine.id] ?? []) : []), [hasFirewall, setFirewall] = useSetting(cardSettings.hasFirewall(slot));
  return (
    <PartRow
      slot={slot} icon={isUnplugged ? Unplug : Network} title={title} facts={facts}
      about={
        <>
          <span className={styles.address}>{address && <b>{address.main}</b>}{address?.note && <small>{address.note}</small>}</span>
          {/* It steps aside in a narrow window, and is still in the menu. */}
          <span className={styles.hardware} style={{ width: 158 }}>{hardwareAddress && <CopyText text={hardwareAddress} />}</span>
          <span className={styles.wall}>Pare-feu<Switch label={`Pare-feu ${withDe(slot)}`} isOn={hasFirewall} set={setFirewall} /></span>
        </>
      }
    >
      <IconButton icon={SlidersHorizontal} label="Options" onClick={open} />
      {presenceOf(state, slot) === "planned" ? <IconButton icon={X} label="Ne pas ajouter" onClick={() => unplug(file, slot)} /> : (
        <MoreMenu
          label="Autres actions"
          families={[
            [...(hardwareAddress ? [{ title: "Copier l’adresse MAC", icon: Copy, choose: () => void navigator.clipboard.writeText(hardwareAddress) }] : []), { title: isUnplugged ? "Rebrancher le câble" : "Débrancher le câble", icon: isUnplugged ? Cable : Unplug, choose: () => file.set(cardSettings.isUnplugged(slot), !isUnplugged) }],
            [{ title: "Retirer", icon: CircleMinus, choose: () => unplug(file, slot) }],
          ]}
        />
      )}
    </PartRow>
  );
}

/** What a network card is plugged into. @param bridges nothing until the server has said it */
export function BridgeChoice({ bridges, machine, value, set }: { bridges: Bridge[] | undefined; machine: Pick<Machine, "kind">; value: string; set: (bridge: string) => void }) {
  // With the one it is on, even if the server does not list it.
  const offered = bridges && (!value || bridges.some(({ name }) => name === value) ? bridges : [...bridges, { name: value, address: undefined, comment: undefined }]);
  // The account may not be allowed to list them.
  if (!offered?.length) return <TextField label="Pont" value={value} set={set} placeholder="vmbr0" />;
  return <ChoiceCards label="Pont" narrowest={150} value={value} set={set} cards={offered.map(({ name, address, comment }) => ({ value: name, title: name, detail: comment ?? address ?? "Sans adresse", help: [address, comment].filter(Boolean).join("\n"), picture: <BridgePicture holdsServer={!!address} icon={name === value ? machineIcon({ kind: machine.kind } as Machine) : undefined} /> }))} />;
}

type Mode = "dhcp" | "auto" | "fixed" | "none";
/** How a container gets its address for one version of IP. Both the address and the gateway are kept while another mode is tried. @property absence how no address was written: nothing at all, or `manual` */
export type Addressing = { version: IPVersion; mode: Mode; address: string; gateway: string; absence: string };
export function addressingIn(part: Part, version: IPVersion): Addressing {
  const own = addressSettings(version, part.slot, "container"), written = part.get(() => own.address), gateway = part.get(() => own.gateway), none = written === "" || written === "manual";
  return { version, gateway, mode: written === "dhcp" || written === "auto" ? written : none ? "none" : "fixed", address: none || written === "dhcp" || written === "auto" ? "" : written, absence: none ? written : "" };
}
export const withAddressing = (part: Part, { version, mode, address, gateway, absence }: Addressing): Part => {
  const own = addressSettings(version, part.slot, "container");
  return part.with(() => own.address, mode === "fixed" ? address : mode === "none" ? absence : mode).with(() => own.gateway, mode === "fixed" ? gateway : "");
};
export const isWhole = ({ version, mode, address, gateway }: Addressing): boolean => mode !== "fixed" || (!!address && !addressFlaw(version, address) && !hostFlaw(version, gateway));

export const AddressingField = ({ addressing, set, neighbour }: { addressing: Addressing; set: (addressing: Addressing) => void; neighbour?: string | undefined }) => {
  const { version, mode, address, gateway } = addressing, title = `IPv${version}`;
  return (
    <Titled title={title}>
      <div style={{ display: "flex", marginBottom: 3 }}><Segments label={title} choices={[{ value: "dhcp", title: "DHCP" }, ...(version === 6 ? [{ value: "auto" as const, title: "SLAAC" }] : []), { value: "fixed", title: "Fixe" }, { value: "none", title: "Aucune" }]} value={mode} choose={mode => set({ ...addressing, mode })} /></div>
      {mode === "fixed" && <div style={{ marginLeft: -42 }}><FixedAddress version={version} address={address} gateway={gateway} set={news => set({ ...addressing, ...news })} example={exampleFor(version, neighbour)} /></div>}
    </Titled>
  );
};

/** Everything about one network card. @param slot nothing for a new card */
function CardSheet({ slot, close }: { slot: string | undefined; close: () => void }) {
  const { file, state, known, machine } = useMachine(), { kind } = machine, isContainer = kind === "container", bridges = known.offers[machine.node]?.bridges, everything = everythingIn(state), isAtLeast = useVersion();
  const [part, setPart] = useState(() => (slot ? new Part(slot, configurationOf(state)) : newCard(kind, everything, bridges?.map(({ name }) => name) ?? [])));
  /** Apart from the part until they are complete: Proxmox has no way to write half of one. */
  const [hardwareAddress, setHardwareAddress] = useState(part.get(slot => cardSettings.hardwareAddress(slot, kind))), [trunks, setTrunks] = useState(part.get(cardSettings.trunks)), [four, setFour] = useState(() => addressingIn(part, 4)), [six, setSix] = useState(() => addressingIn(part, 6));
  const others = cardsOf(everything, "container").filter(card => card.slot !== part.slot).map(({ name }) => name), nameTrouble = isContainer ? cardNameFlaw(part.get(cardSettings.name), others) : undefined, canSetMTU = isContainer || part.get(cardSettings.model) === "virtio", bridge = part.get(cardSettings.bridge), own = { part, set: setPart };
  const confirm = () => {
    const card = part.with(slot => cardSettings.hardwareAddress(slot, kind), tidyHardwareAddress(hardwareAddress)).with(cardSettings.trunks, tidyVLANs(trunks)), sized = canSetMTU ? card : card.with(cardSettings.mtu, null);
    plug(file, isContainer ? withAddressing(withAddressing(sized, four), six) : sized);
  };
  return (
    <Sheet icon={Network} title={slot ? `Carte réseau ${slot}` : "Nouvelle carte réseau"} confirmation={slot ? "Valider" : "Ajouter"} isReady={!nameTrouble && (!isContainer || (isWhole(four) && isWhole(six)))} width={620} close={close} confirm={confirm}>
      <Titled title="Pont"><BridgeChoice bridges={bridges} machine={machine} value={bridge} set={bridge => setPart(part.with(cardSettings.bridge, bridge))} /></Titled>
      <InOneRow>
        {isContainer
          ? <Titled title="Nom"><CheckedField label="Nom" title="Celui de la carte dans le conteneur" value={part.get(cardSettings.name)} set={name => setPart(part.with(cardSettings.name, name))} placeholder="eth0" flaw={nameTrouble} /></Titled>
          : <Titled title="Modèle"><Picker label="Modèle" value={part.get(cardSettings.model)} choices={cardModels} set={model => setPart(part.with(cardSettings.model, model))} width="100%" /></Titled>}
        <Titled title="Adresse MAC"><CheckedField label="Adresse MAC" value={hardwareAddress} set={setHardwareAddress} placeholder="Automatique" flaw={hardwareAddressFlaw(hardwareAddress)} /></Titled>
        <Titled title="VLAN"><NumberField label="VLAN" value={part.get(cardSettings.vlan)} set={vlan => setPart(part.with(cardSettings.vlan, vlan))} min={1} max={4094} placeholder="Aucun" width="100%" /></Titled>
      </InOneRow>
      {isContainer && <Pair><AddressingField addressing={four} set={setFour} neighbour={bridges?.find(({ name }) => name === bridge)?.address} /><AddressingField addressing={six} set={setSix} /></Pair>}
      <Toggles>
        <PartSwitch {...own} setting={cardSettings.hasFirewall} icon={Shield} title="Pare-feu" />
        <AnswerRow icon={Cable} title="Câble branché"><Switch label="Câble branché" isOn={!part.get(cardSettings.isUnplugged)} set={isOn => setPart(part.with(cardSettings.isUnplugged, !isOn))} /></AnswerRow>
        {isContainer && isAtLeast("9.1") && <PartSwitch {...own} setting={cardSettings.isAddressedByHost} icon={Server} title="Adresse gérée par le serveur" help={"Host managed\u00A0: pour un conteneur sans rien pour régler son réseau lui-même."} />}
      </Toggles>
      <Advanced>
        <InOneRow>
          <Titled title="Débit maximal"><NumberField label="Débit maximal" value={part.get(cardSettings.rate)} set={rate => setPart(part.with(cardSettings.rate, rate))} isWhole={false} unit="Mo/s" placeholder="Illimité" width="100%" /></Titled>
          <Titled title="MTU"><div title={canSetMTU ? (isContainer ? undefined : "1 pour celle du pont") : "Avec le modèle VirtIO"}><NumberField label="MTU" value={part.get(cardSettings.mtu)} set={mtu => setPart(part.with(cardSettings.mtu, mtu))} min={isContainer ? 64 : 1} max={isContainer ? 65_535 : 65_520} placeholder="1500" width="100%" disabled={!canSetMTU} /></div></Titled>
          {!isContainer && <Titled title="Files"><div title={"Multiqueue\u00A0: une file par cœur de la machine, pour un réseau très chargé."}><NumberField label="Files" value={part.get(cardSettings.queues)} set={queues => setPart(part.with(cardSettings.queues, queues))} max={64} placeholder="1" width="100%" /></div></Titled>}
          <Titled title="VLAN admis"><CheckedField label="VLAN admis" title={"Trunks\u00A0: les VLAN que la machine peut utiliser elle-même."} value={trunks} set={setTrunks} placeholder="Tous" flaw={vlansFlaw(trunks, kind)} /></Titled>
        </InOneRow>
      </Advanced>
    </Sheet>
  );
}
