import { Power, Tag, Trash2 } from "lucide-react";
import { useState } from "react";
import { Button, Segments } from "../../design/buttons.tsx";
import { Advanced, AnswerRow, CheckedField, NumberField, Pair, Picker, Switch, TextField, Titled, Toggles } from "../../design/controls.tsx";
import { Anchored, type Question, QuestionPopover, Sheet } from "../../design/overlays.tsx";
import { vlansFlaw } from "../../machines/hardware/cards.ts";
import { addInterface, changeInterface, type HostNetwork, type Interface, removeInterface } from "../../proxmox/network.ts";
import { addressFlaw, hostFlaw } from "../../proxmox/typed.ts";
import { type Desk, useHost } from "../host.ts";
import { freeFor, interfaceNameFlaw, wordsFor } from "./words.ts";

const modes = [["active-backup", "Une carte, l’autre en secours"], ["802.3ad", "LACP, avec un commutateur qui le gère"], ["balance-alb", "Répartition sans commutateur"], ["balance-tlb", "Répartition des envois"], ["balance-rr", "Chacune son tour"], ["balance-xor", "Selon le destinataire"], ["broadcast", "Tout partout"]].map(([value, title]) => ({ value: value!, title: title! }));

/** Everything about one interface of a host. @param old the one that changes, as it is, or a new one @param users the machines that are plugged into it */
export function InterfaceSheet({ desk, network, old, isNew, users, close }: { desk: Desk<HostNetwork>; network: HostNetwork; old: Interface; isNew: boolean; users: string[]; close: () => void }) {
  const { session: { link }, node } = useHost(), [own, setOwn] = useState(old), [question, ask] = useState<Question>(), { nature, newcomer, icon } = wordsFor(own), change = (news: Partial<Interface>) => setOwn(own => ({ ...own, ...news })), { name, kind, mode } = own, nameFlaw = isNew ? interfaceNameFlaw(name, network) : undefined;
  const isSound = !nameFlaw && !!name && !addressFlaw(4, own.address) && !hostFlaw(4, own.gateway) && !addressFlaw(6, own.address6) && !hostFlaw(6, own.gateway6) && !vlansFlaw(own.vlans, "virtualMachine");
  const isReady = isSound && (kind === "bond" ? own.members.length > 0 : kind !== "vlan" || name.includes(".") || (!!own.parent && own.tag !== null));
  const cards = (label: string, chosen: string[], set: (cards: string[]) => void) => {
    const choices = [...new Set([...freeFor(network, own), ...chosen])];
    return <Titled title={label}>{choices.length ? <Toggles label={label} choices={choices.map(name => ({ value: name, title: name }))} values={chosen} set={set} /> : <span style={{ color: "var(--secondary)" }}>Toutes sont déjà prises</span>}</Titled>;
  };
  const address = (version: 4 | 6, address: string, gateway: string, set: (news: { address?: string; gateway?: string }) => void) => (
    <Titled title={`IPv${version}`}>
      <CheckedField label={`Adresse IPv${version}`} value={address} set={text => set({ address: text.trim() })} placeholder={version === 4 ? "192.168.1.10/24" : "2001:db8::10/64"} flaw={addressFlaw(version, address)} />
      <CheckedField label={`Passerelle IPv${version}`} value={gateway} set={text => set({ gateway: text.trim() })} placeholder="Passerelle" flaw={hostFlaw(version, gateway)} />
    </Titled>
  );
  return (
    <Sheet
      icon={icon} title={isNew ? newcomer : `${nature} ${name}`} confirmation={isNew ? "Ajouter" : "Enregistrer"} isReady={isReady} width={600} close={close} confirm={() => void desk.ask(() => (isNew ? addInterface(link, node, own) : changeInterface(link, node, old, own)))}
      aside={!isNew && kind !== "eth" && (
        <Anchored>
          {(anchor, hook) => (
            <>
              <Button icon={Trash2} style={hook} disabled={users.length > 0} title={users.length ? `Utilisé par ${users.join(", ")}` : undefined} onClick={() => ask({ text: `Supprimer ${name}\u00A0?`, consequence: "Rien ne change avant «\u00A0Appliquer\u00A0».", confirmation: "Supprimer", perform: () => { close(); void desk.ask(() => removeInterface(link, node, name)); } })}>Supprimer</Button>
              <QuestionPopover anchor={anchor} question={question} close={() => ask(undefined)} fromLeft />
            </>
          )}
        </Anchored>
      )}
    >
      <Pair>
        {isNew && <Titled title="Nom"><CheckedField label="Nom" title={kind === "vlan" ? "Celui de la carte ou du pont, un point, et le numéro du VLAN" : undefined} value={name} set={name => change({ name: name.trim() })} placeholder={kind === "vlan" ? "eno1.10" : ""} flaw={nameFlaw} /></Titled>}
        <Titled title="Commentaire"><TextField label="Commentaire" value={own.comment} set={comment => change({ comment })} /></Titled>
      </Pair>
      {kind === "bridge" && (
        <>
          {cards("Cartes, pour sortir du serveur", own.ports, ports => change({ ports }))}
          <AnswerRow icon={Tag} title="Un VLAN par machine" help="VLAN aware"><Switch label="Un VLAN par machine" isOn={own.isVLANAware} set={isVLANAware => change({ isVLANAware })} /></AnswerRow>
          {own.isVLANAware && <Titled title="VLAN admis"><CheckedField label="VLAN admis" value={own.vlans} set={vlans => change({ vlans })} placeholder="2-4094" flaw={vlansFlaw(own.vlans, "virtualMachine")} /></Titled>}
        </>
      )}
      {kind === "bond" && (
        <>
          {cards("Cartes", own.members, members => change({ members }))}
          <Titled title="Façon de les partager"><Picker label="Façon de les partager" value={mode} set={mode => change({ mode })} choices={modes} width="100%" /></Titled>
          {["802.3ad", "balance-xor"].includes(mode) && <Titled title="Répartir selon"><div style={{ display: "flex" }}><Segments label="Répartir selon" choices={[{ value: "", title: "Carte" }, { value: "layer2+3", title: "Carte et adresse" }, { value: "layer3+4", title: "Adresse et port" }]} value={own.hashPolicy} choose={hashPolicy => change({ hashPolicy })} /></div></Titled>}
          {mode === "active-backup" && own.members.length > 0 && <Titled title="Carte préférée"><Picker label="Carte préférée" value={own.primary} set={primary => change({ primary })} choices={[{ value: "", title: "Aucune" }, ...own.members.map(name => ({ value: name, title: name }))]} width={220} /></Titled>}
        </>
      )}
      {/* `eno1.10` says both by itself. */}
      {kind === "vlan" && !name.includes(".") && (
        <Pair>
          <Titled title="Sur"><Picker label="Sur" value={own.parent} set={parent => change({ parent })} choices={[{ value: "", title: "À choisir" }, ...network.interfaces.filter(({ kind }) => kind !== "vlan").map(({ name }) => ({ value: name, title: name }))]} width="100%" /></Titled>
          <Titled title="Numéro du VLAN"><NumberField label="Numéro du VLAN" value={own.tag} set={tag => change({ tag })} min={1} max={4094} width="100%" /></Titled>
        </Pair>
      )}
      <Pair>
        {address(4, own.address, own.gateway, change)}
        {address(6, own.address6, own.gateway6, ({ address, gateway }) => change({ ...(address === undefined ? {} : { address6: address }), ...(gateway === undefined ? {} : { gateway6: gateway }) }))}
      </Pair>
      <AnswerRow icon={Power} title="Active dès le démarrage du serveur"><Switch label="Active dès le démarrage du serveur" isOn={own.startsWithHost} set={startsWithHost => change({ startsWithHost })} /></AnswerRow>
      <Advanced><Titled title="MTU"><NumberField label="MTU" value={own.mtu} set={mtu => change({ mtu })} min={1280} max={65_520} placeholder="1500" width={120} /></Titled></Advanced>
    </Sheet>
  );
}
