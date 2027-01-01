import { Check, Globe, ListOrdered, Lock, Plus, ShieldAlert, ShieldCheck, ShieldOff } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { Advanced, Switch, Toggles } from "../../design/controls.tsx";
import { Block, Explanation } from "../../design/parts.tsx";
import { rangeIn, spokenList, writeRange } from "../../firewall/address.ts";
import { FirewallDesk } from "../../firewall/desk.ts";
import styles from "../../firewall/firewall.module.css";
import { JournalBlock, namesByAddress } from "../../firewall/JournalBlock.tsx";
import { RuleEditor, ServiceTile } from "../../firewall/RuleEditor.tsx";
import { ClosingSheet, DeskRefusal, Hurdle, RulesBlock } from "../../firewall/RulesBlock.tsx";
import { AddressBook, type Draft, isClosed, isFree, newDraft, passageOf, rulesUsing, type RuleContext, verdictIn, verdicts } from "../../firewall/rules.ts";
import { SavedAddressesBlock } from "../../firewall/SavedAddresses.tsx";
import { doorTo, type Service, serviceIcon, spokenService, usualServices } from "../../firewall/services.ts";
import { WallLog, wallOptions, WallSwitch } from "../../firewall/settings.tsx";
import { useSupplies } from "../../firewall/supplies.ts";
import { PassageTile } from "../../firewall/WallPicture.tsx";
import { type Card, cardSettings, cardsOf } from "../../proxmox/configuration/cards.ts";
import { settings } from "../../proxmox/configuration/settings.ts";
import { type Firewall, newRule, type Rule, wall } from "../../proxmox/firewall.ts";
import { useStore } from "../../store.ts";
import { machineIcon } from "../../words/machines.ts";
import { useMachine } from "../context.ts";
import { configurationOf, failureOf, valueOf } from "../file.ts";
import { FoundArea, MarkOf, OptionGrid, useWanted } from "../marks.tsx";

/** Who can reach the machine, and what it can reach. */
export function FirewallPage() {
  const { session: { link }, known, machine, state, open } = useMachine(), configuration = configurationOf(state), cards = cardsOf(configuration, machine.kind), door = doorTo(configuration.get(settings.system));
  const [desk, server] = useMemo(() => [new FirewallDesk({ is: "machine", machine }, link), new FirewallDesk({ is: "server" }, link)], [link, machine.id]);
  desk.watch.rescue = () => newRule({ macro: door.name });
  const own = useStore(desk.value.state), firewall = desk.in(own), shared = server.in(useStore(server.value.state)), supplies = useSupplies(link), failure = failureOf(own.reading);
  /** @property companions chosen before it was opened, and added with it */
  const [writing, write] = useState<{ draft: Draft; companions: Rule[] }>(), writeOne = (draft: Draft) => write({ draft, companions: [] });
  useEffect(() => {
    // A restored backup brings its own firewall, and somebody may have changed it from the browser.
    const load = () => void (desk.value.load(), server.value.load());
    load();
    window.addEventListener("focus", load);
    return () => window.removeEventListener("focus", load);
  }, [desk, known.endedJobs[machine.id]]);
  if (failure) return <Block title="Pare-feu"><Explanation>{failure}</Explanation></Block>;
  if (!valueOf(own.reading)) return null;

  const bridges = new Set(cards.map(({ bridge }) => bridge)), local = rangeIn(known.offers[machine.node]?.bridges.find(({ name, address }) => address && bridges.has(name))?.address ?? "");
  const context: RuleContext = { services: supplies.services, groups: supplies.groups, book: new AddressBook(firewall, shared), cards: cards.map(({ slot, bridge }) => ({ value: slot, title: `${slot}, ${bridge || "débranchée"}` })), localNetwork: local && writeRange(local) };
  const now = valueOf(state.setup) && cardsOf(valueOf(state.setup)!.current, machine.kind), hurdle = hurdleOf(firewall, now, cards);
  /** Proxmox lets a name go even when rules use it. They then stop meaning anything. */
  const use = (name: string) => {
    const { length } = rulesUsing(firewall, name);
    return length ? (length === 1 ? "Une règle s’en sert, et n’aura plus d’effet." : `${length} règles s’en servent, et n’auront plus d’effet.`) : undefined;
  };
  return (
    <>
      <DeskRefusal desk={desk} write={writeOne} />
      <ProtectionTiles desk={desk} firewall={firewall} cards={cards} now={now ?? []} />
      {hurdle?.is === "nothingSet" ? <FirstRules desk={desk} firewall={firewall} door={door} write={companions => write({ draft: newDraft(), companions })} /> : (
        <>
          {hurdle?.is === "off" && <Hurdle icon={ShieldOff} text="Le pare-feu est éteint&nbsp;: ces règles n’ont pas encore d’effet"><Button weight="primary" onClick={() => desk.set(wall.isOn, true)}>Activer le pare-feu</Button></Hurdle>}
          {hurdle?.is === "noCardBehind" && <Hurdle icon={ShieldAlert} text="Aucune carte réseau ne passe par le pare-feu&nbsp;: il ne filtre rien"><PutBehind desk={desk} slot={hurdle.slot} /></Hurdle>}
          {hurdle?.is === "noCard" && <Hurdle icon={ShieldAlert} text="Cette machine n’a pas de carte réseau&nbsp;: il n’y a rien à filtrer" />}
          {hurdle?.is === "serverOff" && <Hurdle icon={ShieldAlert} text="Le pare-feu du serveur est éteint&nbsp;: rien n’est filtré"><Button weight="primary" onClick={() => open({ is: "host", section: "firewall" })}>Voir celui du serveur</Button></Hurdle>}
          <RulesBlock desk={desk} firewall={firewall} context={context} nothing={isClosed(firewall) ? { icon: Lock, text: `Rien n’entre dans ${machine.name}` } : { icon: ListOrdered, text: "Aucune règle" }} starters={usualServices} isMain={!hurdle} write={writeOne} />
        </>
      )}
      <SavedAddressesBlock desk={desk} firewall={firewall} use={use} />
      {!hurdle && <JournalBlock desk={desk} firewall={firewall} link={link} rules={firewall.rules} context={context} names={namesByAddress(known)} write={writeOne} />}
      <SettingsBlock desk={desk} firewall={firewall} />
      {writing && <RuleEditor draft={writing.draft} context={context} close={() => write(undefined)} confirm={rule => desk.ask([...writing.companions.map(rule => ({ is: "addRule" as const, rule })), { is: writing.draft.isNew ? "addRule" : "replaceRule", rule }])} />}
      <ClosingSheet desk={desk} title={`Plus rien n’entrera dans ${machine.name}`} consequence={`Aucune règle n’accepte de connexion\u00A0: ${spokenService(door)} et les sites web seront coupés.`} confirmation="Tout fermer" rescue={`Laisser entrer ${spokenService(door)}`} />
    </>
  );
}

/** What stands between the rules and any effect, one thing at a time: getting past it is the next thing to press. `nothingSet`: no rule, and the firewall is off. `serverOff` is not to be pressed from here: that one also decides who gets into the server itself, and its own page asks first. */
type Obstacle = { is: "nothingSet" | "off" | "noCard" | "serverOff" } | { is: "noCardBehind"; slot: string };
/** @param now the cards the machine runs with, nothing until they have been read @param next those it will have once its changes are applied */
function hurdleOf(firewall: Firewall, now: Card[] | undefined, next: Card[]): Obstacle | undefined {
  if (!firewall.options.get(wall.isOn)) return { is: firewall.rules.length ? "off" : "nothingSet" };
  // A card on its way in, or on its way out, is no reason to say anything.
  if (now && ![...now, ...next].some(({ hasFirewall }) => hasFirewall)) return next[0] ? { is: "noCardBehind", slot: next[0].slot } : { is: "noCard" };
  return firewall.isServerOn === false ? { is: "serverOff" } : undefined;
}

/** Puts a card behind the firewall, or takes it out. That belongs to the machine: nothing is sent before it is applied. */
function usePut(desk: FirewallDesk) {
  const { file } = useMachine();
  return (slot: string, isBehind: boolean) => desk.warn(isBehind && isClosed(desk.firewall), () => file.set(cardSettings.hasFirewall(slot), isBehind));
}
const PutBehind = ({ desk, slot }: { desk: FirewallDesk; slot: string }) => {
  const put = usePut(desk);
  return <Button weight="primary" onClick={() => put(slot, true)}>{`Y faire passer ${slot}`}</Button>;
};

/** Whether the firewall really stands between a machine and its network. */
function protectionOf(firewall: Firewall, cards: Card[]): { title: string; icon: typeof Lock; tint?: string } {
  const around = cards.filter(({ hasFirewall }) => !hasFirewall), warned = (title: string) => ({ title, icon: ShieldAlert, tint: "var(--warning)" });
  if (!firewall.options.get(wall.isOn)) return { title: "Non protégée", icon: ShieldOff };
  if (firewall.isServerOn === false || around.length === cards.length) return warned("Sans effet");
  if (around.length) return warned("En partie protégée");
  return isFree(passageOf("in", firewall)) ? warned("Ouverte à tout") : { title: "Protégée", icon: ShieldCheck, tint: "var(--good)" };
}

/** Whether the machine is protected, what gets in and what gets out. @param now the cards it runs with */
function ProtectionTiles({ desk, firewall, cards, now }: { desk: FirewallDesk; firewall: Firewall; cards: Card[]; now: Card[] }) {
  const { machine } = useMachine(), put = usePut(desk), { title, icon: Icon, tint } = protectionOf(firewall, now), isOn = firewall.options.get(wall.isOn), own = machineIcon(machine);
  return (
    <FoundArea options={[wallOptions.isOn, wallOptions.incomingPolicy, wallOptions.outgoingPolicy]}>
      <div className={styles.tiles}>
        <section className={styles.tile} style={tint ? { "--tint": tint } as React.CSSProperties : undefined}>
          <header><Icon size={14} strokeWidth={2} aria-hidden /><span>Pare-feu</span><Switch label="Pare-feu" isOn={isOn} set={isOn => desk.set(wall.isOn, isOn)} /></header>
          <div>
            <strong title={firewall.isServerOn === undefined ? "Proxmox ne filtre que si son pare-feu général est allumé lui aussi." : undefined}>{title}</strong>
            {/* That is written in the machine, so it waits to be applied like the rest of it. */}
            {cards.length > 0 && <footer><span>Cartes filtrées {cards.map(({ slot }) => <MarkOf key={slot} of={slot} />)}</span><Toggles label="Cartes filtrées" choices={cards.map(({ slot }) => ({ value: slot, title: slot }))} values={cards.filter(({ hasFirewall }) => hasFirewall).map(({ slot }) => slot)} set={chosen => cards.forEach(({ slot, hasFirewall }) => hasFirewall !== chosen.includes(slot) && put(slot, !hasFirewall))} /></footer>}
          </div>
        </section>
        <PassageTile direction="in" isOn={isOn} passage={passageOf("in", firewall)} from={Globe} to={own} policy={firewall.options.get(wall.incomingPolicy)} set={policy => desk.set(wall.incomingPolicy, policy)} />
        <PassageTile direction="out" isOn={isOn} passage={passageOf("out", firewall)} from={own} to={Globe} policy={firewall.options.get(wall.outgoingPolicy)} set={policy => desk.set(wall.outgoingPolicy, policy)} />
      </div>
    </FoundArea>
  );
}

/** Before anything is set: what may come in is chosen first, then one press writes the rules that say so and turns the firewall on. @param door how people get into this machine, chosen from the start so that nobody is shut out @param write opens the editor for something else, and is given the rules already chosen */
function FirstRules({ desk, firewall, door, write }: { desk: FirewallDesk; firewall: Firewall; door: Service; write: (rules: Rule[]) => void }) {
  const { machine } = useMachine(), [chosen, setChosen] = useState([door.name]), services = [door, ...usualServices.filter(({ name }) => name !== door.name && name !== "SSH")], accepted = services.filter(({ name }) => chosen.includes(name));
  // The last one first, since Proxmox puts each new rule above the others.
  const rules = accepted.toReversed().map(({ name }) => newRule({ macro: name })), rest = verdictIn(firewall.options.get(wall.incomingPolicy)) ?? "DROP", names = spokenList(accepted.map(spokenService));
  const outcome = rest === "ACCEPT" ? "Tout entrera" : !accepted.length ? "Rien n’entrera" : `${names.charAt(0).toUpperCase()}${names.slice(1)} ${accepted.length === 1 ? "entrera" : "entreront"}, le reste sera ${verdicts[rest].outcome.toLowerCase()}`;
  return (
    <Block title={`Que laisser entrer dans ${machine.name}\u00A0?`}>
      <div className={`${styles.services} ${styles.wide}`}>
        {services.map(service => {
          const isChosen = chosen.includes(service.name);
          return <ServiceTile key={service.name} icon={serviceIcon(service)} title={service.name} detail={service.ports} isChosen={isChosen} choose={() => setChosen(isChosen ? chosen.filter(name => name !== service.name) : [...chosen, service.name])} mark={isChosen && <Check size={16} strokeWidth={2.5} aria-hidden />} />;
        })}
        <ServiceTile icon={Plus} title="Autre chose" detail="Service ou port" isChosen={false} choose={() => write(rules)} />
      </div>
      {/* The firewall comes last: until then, nothing is cut. */}
      <div className={styles.outcome}>{outcome}<Button weight="primary" onClick={() => desk.ask([...rules.map(rule => ({ is: "addRule" as const, rule })), desk.setting(wall.isOn, true)])}>Activer le pare-feu</Button></div>
    </Block>
  );
}

/** Settings of the firewall as a whole. */
function SettingsBlock(own: { desk: FirewallDesk; firewall: Firewall }) {
  const rare = [wallOptions.addresses, wallOptions.neighborDiscovery, wallOptions.routerAdvertisement], isChanged = ({ setting }: (typeof rare)[number]) => own.firewall.options.options[setting.option] !== undefined;
  return (
    <Block title="Réglages">
      <OptionGrid>
        <WallSwitch {...own} option={wallOptions.dhcp} help="Laisse passer les réponses du serveur DHCP, même si le reste est ignoré." />
        <WallLog {...own} option={wallOptions.incomingLog} help="Note ce qu’aucune règle ne mentionne, à l’entrée." />
        <WallSwitch {...own} option={wallOptions.hardwareAddresses} help="Arrête ce qui part avec une autre adresse MAC que celle de la carte." />
        <WallLog {...own} option={wallOptions.outgoingLog} help="Note ce qu’aucune règle ne mentionne, à la sortie." />
      </OptionGrid>
      <Advanced used={rare.filter(isChanged).map(({ title }) => title)} isWanted={useWanted(rare)}>
        <OptionGrid>
          <WallSwitch {...own} option={wallOptions.addresses} help="Arrête ce qui part avec une autre adresse IP que celles données à la carte." />
          <WallSwitch {...own} option={wallOptions.neighborDiscovery} help="NDP&nbsp;: sans elle, IPv6 ne trouve plus les autres machines." />
          <WallSwitch {...own} option={wallOptions.routerAdvertisement} help="RA&nbsp;: à réserver à une machine qui sert de routeur." />
        </OptionGrid>
      </Advanced>
    </Block>
  );
}
