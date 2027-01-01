import { Globe, ListOrdered, Lock, Server, ShieldAlert, ShieldCheck, ShieldOff } from "lucide-react";
import { type CSSProperties, useEffect, useMemo, useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { Advanced, Switch } from "../../design/controls.tsx";
import { Block, Explanation } from "../../design/parts.tsx";
import { guess, writeRange } from "../../firewall/address.ts";
import type { FirewallDesk } from "../../firewall/desk.ts";
import wallStyles from "../../firewall/firewall.module.css";
import { JournalBlock, namesByAddress } from "../../firewall/JournalBlock.tsx";
import { RuleEditor } from "../../firewall/RuleEditor.tsx";
import { DeskRefusal, Hurdle, RulesBlock } from "../../firewall/RulesBlock.tsx";
import { type Draft, isClosed, newDraft, type RuleContext, verdicts } from "../../firewall/rules.ts";
import { SavedAddressesBlock } from "../../firewall/SavedAddresses.tsx";
import { serviceNamed } from "../../firewall/services.ts";
import { wallOptions, WallLog, WallPicker, WallSwitch } from "../../firewall/settings.tsx";
import { useServices } from "../../firewall/supplies.ts";
import { PassageTile } from "../../firewall/WallPicture.tsx";
import { failureOf, valueOf } from "../../machines/file.ts";
import { OptionGrid, RefusalNotice } from "../../machines/marks.tsx";
import type { AddressSet } from "../../proxmox/firewall.ts";
import { wall } from "../../proxmox/firewall.ts";
import { isAtLeast } from "../../proxmox/host.ts";
import { useStore } from "../../store.ts";
import { useHost } from "../host.ts";
import { HostFrame } from "../HostFrame.tsx";
import { ServerFirewallDesk } from "./desk.ts";
import { DoorWatch } from "./DoorWatch.tsx";
import { GroupsBlock } from "./GroupsBlock.tsx";
import { LimitsSheet } from "./LimitsSheet.tsx";
import { serverOptions } from "./options.ts";
import { RaiseSheet } from "./RaiseSheet.tsx";
import { placeOf, SharedUses } from "./uses.ts";
import { advisedOpening, bookOf, type HostWall, isUp, passageThrough, ruleFor, rulesOf, trustedNetwork } from "./wall.ts";

/** Two names mean something to Proxmox by themselves. */
const meaningOf = ({ name }: AddressSet) => ({ management: "Toujours admis", blacklist: "Toujours refusé" })[name];

/** The firewall of the whole server, that of each host, and what machines share. */
export function ServerFirewallPage() {
  const { session, known, cluster, node } = useHost(), desk = useMemo(() => new ServerFirewallDesk(session, node), [session, node]), around = useStore(desk.around), { link } = session, { version } = known.hosts[node] ?? {}, services = useServices(link);
  const readings = [useStore(desk.whole.value.state).reading, useStore(desk.own.value.state).reading], failure = readings.map(failureOf).find(Boolean), isRead = readings.every(reading => valueOf(reading)), { whole, own } = desk;
  /** A rule being written, and the list it goes to. */
  const [writing, setWriting] = useState<{ draft: Draft; list: FirewallDesk }>(), write = (draft: Draft, list: FirewallDesk) => setWriting({ draft, list }), [isRaising, setRaising] = useState(false);
  useEffect(() => {
    // Somebody may have changed it from the browser.
    const load = () => void desk.load();
    load();
    window.addEventListener("focus", load);
    return () => window.removeEventListener("focus", load);
  }, [desk]);
  const state = around.work ? { text: `${around.work}…`, tint: "var(--accent)" } : undefined, notices = around.setback && <RefusalNotice dismiss={desk.dismissSetback}>{around.setback}</RefusalNotice>;
  if (!isRead) return <HostFrame section="firewall" state={state}>{notices}{failure && <Explanation>{failure}</Explanation>}</HostFrame>;

  const stands = desk.wall(), isOn = whole.firewall.options.get(wall.isOn), isAlone = !own.firewall.rules.length && cluster.nodes.length === 1, near = trustedNetwork(stands), { visitor } = desk.doorstep;
  const uses = new SharedUses(node, stands, around.guests.map(({ machine, firewall }) => ({ name: machine.name, firewall })), around.knowsEveryGuest), rescue = ruleFor(advisedOpening(stands, desk.doorstep));
  /** @param list where the rule goes, nothing for a group: it holds no other, and is not about a card */
  const contextFor = (list?: FirewallDesk): RuleContext => {
    const isGroup = list !== whole && list !== own;
    return {
      services, groups: isGroup ? undefined : desk.groups, book: bookOf(stands), cards: isGroup ? [] : (known.offers[node]?.bridges ?? []).map(({ name }) => ({ value: name, title: name })), localNetwork: near && writeRange(near),
      canForward: own.firewall.options.get(wall.usesNftables) && isAtLeast(version, "8.3"),
    };
  };
  const names = namesByAddress(known);
  if (visitor) names.set(writeRange(visitor), "cet ordinateur");
  const starters = ["SSH", "Ping"].map(serviceNamed);
  return (
    <HostFrame section="firewall" state={state}>
      {notices}
      {[whole, own].map(list => <DeskRefusal key={list.place.is} desk={list} write={draft => write(draft, list)} />)}
      <Tiles desk={desk} stands={stands} raise={() => setRaising(true)} />
      {!isOn && <Hurdle icon={ShieldOff} text="Le pare-feu est éteint&nbsp;: rien n’est filtré, même devant les machines"><Button weight="primary" disabled={!!around.work} onClick={() => setRaising(true)}>Allumer…</Button></Hurdle>}
      {isOn && rescue && desk.openness(stands) === guess.no && <Hurdle icon={ShieldAlert} text={`Cet ordinateur ne pourrait plus revenir dans ${node}`}><Button weight="primary" onClick={() => whole.ask([{ is: "addRule", rule: rescue }])}>Lui garder une porte</Button></Hurdle>}
      {!isAlone && <RulesBlock desk={own} firewall={own.firewall} context={contextFor(own)} title={`Règles propres à ${node}`} nothing={{ icon: ListOrdered, text: "Aucune règle" }} starters={starters} isMain={false} write={draft => write(draft, own)} />}
      <RulesBlock
        desk={whole} firewall={whole.firewall} context={contextFor(whole)} title={isAlone ? "Règles" : "Règles communes"} nothing={isUp(stands) && isAlone && isClosed(whole.firewall) ? { icon: Lock, text: `Seul le réseau local entre dans ${node}` } : { icon: ListOrdered, text: "Aucune règle" }}
        starters={starters} isMain={isUp(stands)} {...(isAlone ? { elsewhere: { title: `Règle propre à ${node}…`, write: () => write(newDraft(), own) } } : {})} write={draft => write(draft, whole)}
      />
      <GroupsBlock desk={desk} uses={uses} context={contextFor()} write={write} />
      <SavedAddressesBlock desk={whole} firewall={whole.firewall} use={name => uses.warning(uses.ofName(name))} place={name => placeOf(uses.ofName(name))} meaning={meaningOf} />
      {isUp(stands) && <JournalBlock desk={own} firewall={own.firewall} link={link} rules={rulesOf(stands)} context={contextFor(whole)} names={names} write={draft => write(draft, whole)} />}
      <OptionsBlock desk={desk} version={version} />
      {isRaising && <RaiseSheet desk={desk} close={() => setRaising(false)} />}
      {writing && <RuleEditor draft={writing.draft} context={contextFor(writing.list)} close={() => setWriting(undefined)} confirm={rule => writing.list.ask([{ is: writing.draft.isNew ? "addRule" : "replaceRule", rule }])} />}
      <DoorWatch desk={desk} watched={whole} />
      <DoorWatch desk={desk} watched={own} />
    </HostFrame>
  );
}

/** Whether the server filters anything, what gets into the host and what gets out of it. @param raise asked for before it goes up */
function Tiles({ desk, stands, raise }: { desk: ServerFirewallDesk; stands: HostWall; raise: () => void }) {
  const { whole } = desk, { work, guests } = desk.around.get(), isOn = whole.firewall.options.get(wall.isOn), isWholly = isUp(stands), filtered = isOn ? guests.filter(({ isFiltered }) => isFiltered).map(({ machine }) => machine.name) : [], Icon = isOn ? ShieldCheck : ShieldOff;
  return (
    <div className={wallStyles.tiles}>
      <section className={wallStyles.tile} style={isOn ? ({ "--tint": "var(--good)" } as CSSProperties) : undefined}>
        <header><Icon size={14} strokeWidth={2} aria-hidden /><span>Pare-feu</span><Switch label="Pare-feu" isOn={isOn} disabled={!!work} set={isOn => (isOn ? raise() : whole.set(wall.isOn, false))} /></header>
        <div>
          <strong>{work ? "En essai" : isWholly ? "Allumé" : isOn ? "Machines seulement" : "Éteint"}</strong>
          <footer style={{ flexDirection: "column", alignItems: "flex-start", gap: 2 }}><small>Machines filtrées</small><span style={{ color: "var(--ink)" }}>{filtered.join(", ") || "Aucune"}</span></footer>
        </div>
      </section>
      <PassageTile direction="in" isOn={isWholly} passage={passageThrough(stands, "in")} from={Globe} to={Server} policy={whole.firewall.options.get(wall.incomingPolicy)} set={policy => whole.set(wall.incomingPolicy, policy)} />
      <PassageTile direction="out" isOn={isWholly} passage={passageThrough(stands, "out")} from={Server} to={Globe} policy={whole.firewall.options.get(wall.outgoingPolicy)} set={policy => whole.set(wall.outgoingPolicy, policy)} />
    </div>
  );
}

function OptionsBlock({ desk, version }: { desk: ServerFirewallDesk; version: string | undefined }) {
  const [setsLimits, setLimits] = useState(false), own = { desk: desk.own, firewall: desk.own.firewall }, whole = { desk: desk.whole, firewall: desk.whole.firewall };
  return (
    <Block title="Réglages">
      <OptionGrid>
        <WallSwitch {...own} option={serverOptions.host} help="Éteint, seules les machines sont filtrées." />
        <WallLog {...own} option={wallOptions.incomingLog} help="Note ce qu’aucune règle ne mentionne, à l’entrée." />
        <WallSwitch {...own} option={serverOptions.floods} help="SYN flood&nbsp;: retient qui ouvre des connexions par centaines sans s’en servir." />
        <WallLog {...own} option={wallOptions.outgoingLog} help="Note ce qu’aucune règle ne mentionne, à la sortie." />
      </OptionGrid>
      <Advanced>
        <OptionGrid>
          <WallSwitch {...own} option={serverOptions.flags} help="tcpflags&nbsp;: des combinaisons de drapeaux TCP qu’aucun programme n’envoie." />
          <WallLog {...own} option={serverOptions.flagsLog} />
          <WallSwitch {...own} option={serverOptions.smurfs} help="nosmurfs&nbsp;: ce qui prétend venir d’une adresse de diffusion." />
          <WallLog {...own} option={serverOptions.smurfsLog} />
          <WallSwitch {...own} option={serverOptions.neighbors} help="NDP&nbsp;: sans elle, IPv6 ne trouve plus les autres machines." />
          <WallSwitch {...whole} option={serverOptions.frames} help="ebtables&nbsp;: entre les machines, sur tous les serveurs." />
          <WallSwitch {...own} option={serverOptions.invalid} help="nf_conntrack_allow_invalid&nbsp;: utile quand l’aller et le retour ne passent pas par le même chemin." />
          <WallSwitch {...own} option={serverOptions.connections} help="log_nf_conntrack" />
          {isAtLeast(version, "8.2") && <WallSwitch {...own} option={serverOptions.nftables} help="Encore à l’essai chez Proxmox. Il filtre aussi ce que le serveur fait passer d’un réseau à l’autre." />}
          {own.firewall.options.get(wall.usesNftables) && isAtLeast(version, "8.3") && (
            <>
              <WallPicker {...whole} option={serverOptions.forwarded} choices={(["ACCEPT", "DROP"] as const).map(verdict => ({ value: verdict, title: verdicts[verdict].outcome }))} />
              <WallLog {...own} option={serverOptions.forwardedLog} />
            </>
          )}
        </OptionGrid>
        <div><Button onClick={() => setLimits(true)}>Limites et protocoles…</Button></div>
      </Advanced>
      {setsLimits && <LimitsSheet whole={desk.whole} own={desk.own} close={() => setLimits(false)} />}
    </Block>
  );
}
