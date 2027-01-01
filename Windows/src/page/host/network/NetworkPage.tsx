import { Cable, House, Link as LinkIcon, Plus, SlidersHorizontal, Tag, Waypoints } from "lucide-react";
import { type CSSProperties, useEffect, useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { IconButton } from "../../design/controls.tsx";
import { Anchored, FloatingBar, NativeMenu, Popover, type Question, QuestionPopover } from "../../design/overlays.tsx";
import { Block, Explanation, ListRow } from "../../design/parts.tsx";
import { RefusalNotice } from "../../machines/marks.tsx";
import { pathOf } from "../../proxmox/calls.ts";
import { loadOf, type Machine } from "../../proxmox/cluster.ts";
import { type Card, cardsOf } from "../../proxmox/configuration/cards.ts";
import { applyNetwork, type HostNetwork, type Interface, newInterface, readingNetwork, revertNetwork } from "../../proxmox/network.ts";
import { readSetup } from "../../proxmox/setup.ts";
import { attempt } from "../../servers/link.ts";
import { withDe } from "../../words/french.ts";
import { machineIcon, standing } from "../../words/machines.ts";
import { type Desk, useDesk, useHost } from "../host.ts";
import styles from "../host.module.css";
import { HostFrame } from "../HostFrame.tsx";
import { InterfaceSheet } from "./InterfaceSheet.tsx";
import { addressesOf, freeName, isKnown, wordsFor } from "./words.ts";

/** A machine on a bridge. */
type Guest = { machine: Machine; card: Card };

/** The network of a host: each bridge with the card that leads out of it, and the machines plugged into it. */
export function NetworkPage() {
  const { session: { link }, known, cluster, node, open } = useHost(), desk = useDesk(() => readingNetwork(link, node), [link, node]), network = desk.value, [guests, setGuests] = useState<Guest[]>([]), [sheet, setSheet] = useState<{ own: Interface; isNew: boolean }>();
  useEffect(() => {
    let isOver = false;
    void Promise.all(cluster.machines.filter(machine => machine.node === node).map(async machine => {
      const answer = await attempt(() => link.get([...pathOf(machine), "pending"], readSetup));
      return "value" in answer ? cardsOf(answer.value.next, machine.kind).map(card => ({ machine, card })) : [];
    })).then(found => !isOver && setGuests(found.flat()));
    return () => { isOver = true; };
  }, [link, node, network]);
  const on = (bridge: string) => guests.filter(({ card }) => card.bridge === bridge), held = new Set(network?.interfaces.filter(({ kind }) => kind === "bridge").flatMap(({ ports }) => ports)), others = network?.interfaces.filter(({ kind, name }) => kind !== "bridge" && !held.has(name)) ?? [];
  const edit = (own: Interface) => isKnown(own) && <IconButton icon={SlidersHorizontal} label={`Modifier ${own.name}`} onClick={() => setSheet({ own, isNew: false })} />;
  const detailOf = ({ machine, card }: Guest) => [card.slot, (card.address && card.address !== "dhcp" ? card.address : undefined) ?? known.addresses[machine.id]?.[0], card.vlan && `VLAN ${card.vlan}`, card.isUnplugged && "débranchée"].filter(Boolean).join("\u2003");
  return (
    <>
      <HostFrame section="network" commands={network && (
        <>
          <Button weight="primary" icon={Plus} popoverTarget="add-interface" style={{ anchorName: "--add-interface" } as CSSProperties}>Ajouter</Button>
          <NativeMenu id="add-interface" anchor="--add-interface" families={[[
            { title: "Pont…", icon: Waypoints, choose: () => setSheet({ own: newInterface("bridge", freeName(network, "vmbr")), isNew: true }) }, { title: "Agrégat de cartes…", icon: LinkIcon, choose: () => setSheet({ own: newInterface("bond", freeName(network, "bond")), isNew: true }) },
            { title: "VLAN…", icon: Tag, choose: () => setSheet({ own: newInterface("vlan"), isNew: true }) },
          ]]} />
        </>
      )}>
        {desk.refusal && <RefusalNotice dismiss={() => desk.setRefusal(undefined)}>{desk.refusal}</RefusalNotice>}
        {desk.failure && <Explanation>{desk.failure}</Explanation>}
        {network?.interfaces.filter(({ kind }) => kind === "bridge").map(bridge => (
          <Block key={bridge.name} title={bridge.name} count={[bridge.comment, ...addressesOf(bridge)].filter(Boolean).join("\u2003") || undefined} actions={<div style={{ display: "flex", alignItems: "center", gap: 12 }}>{bridge.isVLANAware && <small title="Chaque machine peut y être sur un VLAN à elle" style={{ color: "var(--secondary)" }}>VLAN</small>}{edit(bridge)}</div>}>
            <div>
              {!bridge.ports.length && <ListRow icon={House} title="Aucune carte" detail="Un réseau entre ses machines seulement" />}
              {bridge.ports.map(name => {
                const port = network.interfaces.find(other => other.name === name);
                return <ListRow key={name} icon={port ? wordsFor(port).icon : Cable} {...(port?.isActive ? { tint: "var(--good)" } : {})} title={name} detail={[port ? wordsFor(port).nature : "Absente", port?.comment, bridge.gateway && `vers ${bridge.gateway}`].filter(Boolean).join("\u2003")}>{port && edit(port)}</ListRow>;
              })}
              {on(bridge.name).map(guest => { const { tint } = standing(guest.machine, cluster); return <ListRow key={`${guest.machine.id} ${guest.card.slot}`} icon={machineIcon(guest.machine)} {...(tint ? { tint } : {})} title={guest.machine.name} detail={detailOf(guest)}><Button onClick={() => open({ is: "machine", id: guest.machine.id, tab: "hardware" })}>Ouvrir</Button></ListRow>; })}
            </div>
          </Block>
        ))}
        {others.length > 0 && <Block title="Autres interfaces" count={others.length}><div>{others.map(own => <ListRow key={own.name} icon={wordsFor(own).icon} {...(own.isActive ? { tint: "var(--good)" } : {})} title={own.name} detail={[wordsFor(own).nature, ...addressesOf(own), own.members.join(", "), own.comment].filter(Boolean).join("\u2003")}>{edit(own)}</ListRow>)}</div></Block>}
      </HostFrame>
      {network && (network.pending || desk.work) && <PendingBar desk={desk} network={network} guests={guests} />}
      {sheet && network && <InterfaceSheet desk={desk} network={network} old={sheet.own} isNew={sheet.isNew} users={[...new Set(on(sheet.own.name).map(({ machine }) => machine.name))].sort()} close={() => setSheet(undefined)} />}
    </>
  );
}

/** What is written and not in use yet. It floats above the page until that is settled. */
function PendingBar({ desk, network, guests }: { desk: Desk<HostNetwork>; network: HostNetwork; guests: Guest[] }) {
  const { session: { link }, node } = useHost(), [showsDifference, showDifference] = useState(false), [question, ask] = useState<Question>(), isApplying = !!desk.work, names = [...new Set(guests.filter(({ machine }) => loadOf(machine)).map(({ machine }) => machine.name))].sort();
  const apply = () => ask({
    text: `Appliquer le nouveau réseau ${withDe(node)}\u00A0?`, confirmation: "Appliquer", perform: () => void desk.follow("Application du réseau", () => applyNetwork(link, node)),
    consequence: `${names.length ? `${names.join(", ")}\u00A0: leur réseau peut se couper un instant. ` : ""}Si le serveur ne répond plus ensuite, il faudra un écran et un clavier branchés dessus pour revenir en arrière.`,
  });
  return (
    <FloatingBar>
      <i />
      <span>{isApplying ? "Application du réseau…" : "Réseau modifié, pas encore appliqué"}</span>
      <Anchored>{(anchor, hook) => <><Button weight="quiet" style={hook} disabled={isApplying} onClick={() => showDifference(true)}>Voir</Button><Popover anchor={anchor} isOpen={showsDifference} close={() => showDifference(false)}><div className={styles.diff}>{network.pending}</div></Popover></>}</Anchored>
      <Button weight="quiet" disabled={isApplying} onClick={() => void desk.ask(() => revertNetwork(link, node))}>Abandonner</Button>
      <Anchored>{(anchor, hook) => <><Button weight="primary" style={hook} disabled={isApplying} onClick={apply}>Appliquer</Button><QuestionPopover anchor={anchor} question={question} close={() => ask(undefined)} /></>}</Anchored>
    </FloatingBar>
  );
}
