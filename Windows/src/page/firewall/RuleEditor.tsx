import { Globe, House, type LucideIcon, Pencil, Plus, SlidersHorizontal, SquareStack, Tag, X } from "lucide-react";
import { type ReactNode, useState } from "react";
import { Segments } from "../design/buttons.tsx";
import { CheckedField, IconButton, Picker, TextField, Titled } from "../design/controls.tsx";
import { Sheet } from "../design/overlays.tsx";
import { ChoiceLines } from "../machines/hardware/Choices.tsx";
import type { Firewall, Rule } from "../proxmox/firewall.ts";
import { addressInRule, flawIn, portsInRule } from "./address.ts";
import styles from "./firewall.module.css";
import { allVerdicts, checkedTransport, directions, type Draft, groupSummary, hasMessages, hasPorts, inWords, logLevels, type Matter, messageKinds, type RuleContext, ruleIn, sketchOf, type Transport, turned, verdictHelp, verdicts } from "./rules.ts";
import { matchingServices, type Service, serviceIcon, serviceNamed, usualServices } from "./services.ts";

type DraftProps = { draft: Draft; change: (news: Partial<Draft>) => void };
type Extra = "otherPlace" | "sourcePorts" | "card" | "log" | "comment";
const extras: Extra[] = ["otherPlace", "sourcePorts", "card", "log", "comment"];
const titleOf = (extra: Extra, { direction }: Draft) => ({ otherPlace: direction === "out" ? "Depuis une adresse" : "Vers une adresse", sourcePorts: "Port d’origine", card: "Carte réseau", log: "Journal", comment: "Commentaire" })[extra];
const cleared = (extra: Extra, { direction }: Draft): Partial<Draft> => ({ otherPlace: direction === "out" ? { source: undefined } : { destination: undefined }, sourcePorts: { sourcePorts: "" }, card: { card: "" }, log: { log: "" }, comment: { comment: "" } })[extra];
const isFilled = (extra: Extra, draft: Draft) => Object.entries(cleared(extra, draft)).some(([name, empty]) => draft[name as keyof Draft] !== empty);

/** Writes a rule. The title says it as it takes shape; what is rarely needed is added one thing at a time. */
export function RuleEditor({ draft: first, context, close, confirm }: { draft: Draft; context: RuleContext; close: () => void; confirm: (rule: Rule) => void }) {
  const [draft, setDraft] = useState(first), [query, setQuery] = useState(""), [shown, setShown] = useState<Extra[]>(() => extras.filter(extra => isFilled(extra, first))), change = (news: Partial<Draft>) => setDraft(draft => ({ ...draft, ...news }));
  const { matter, direction, verdict } = draft, sketch = sketchOf(draft), rule = ruleIn(draft), isGroup = matter.is === "group";
  // With one card, a rule for that card is a rule for all of them.
  const isOffered = (extra: Extra) => ({ otherPlace: !isGroup, log: !isGroup, sourcePorts: hasPorts(draft), card: context.cards.length > 1 || !!draft.card, comment: true })[extra], missing = extras.filter(extra => !shown.includes(extra) && isOffered(extra));
  const leave = (extra: Extra) => {
    change(cleared(extra, draft));
    setShown(shown.filter(other => other !== extra));
  };
  // The one that matters most is where it comes from when it comes in, and where it goes when it goes out.
  const place = (isMain: boolean) => {
    const isSource = (direction !== "out") === isMain;
    return <PlacePicker key={String(isMain)} title={isSource ? "Depuis" : "Vers"} text={isSource ? draft.source : draft.destination} set={text => change(isSource ? { source: text } : { destination: text })} context={context} remove={isMain ? undefined : () => leave("otherPlace")} />;
  };
  const row = (extra: Extra, control: ReactNode) => <div key={extra} className={styles.extra}><b>{titleOf(extra, draft)}</b>{control}<IconButton icon={X} label="Enlever" isFilled={false} onClick={() => leave(extra)} /></div>;
  const editors: Record<Extra, () => ReactNode> = {
    otherPlace: () => place(false),
    sourcePorts: () => row("sourcePorts", <CheckedField label="Port d’origine" value={draft.sourcePorts} set={sourcePorts => change({ sourcePorts })} placeholder="Tous" flaw={flawIn(() => portsInRule(draft.sourcePorts))} autoFocus={!draft.sourcePorts} />),
    card: () => row("card", <Picker label="Carte réseau" value={draft.card} set={card => change({ card })} choices={[{ value: "", title: "Toutes" }, ...context.cards]} width="100%" />),
    log: () => row("log", <Picker label="Journal" value={draft.log} set={log => change({ log })} choices={[{ value: "", title: "Non" }, ...logLevels]} width="100%" />),
    comment: () => row("comment", <TextField label="Commentaire" value={draft.comment} set={comment => change({ comment })} autoFocus={!draft.comment} />),
  };
  return (
    // Return belongs to the search as long as it is in use.
    <Sheet icon={directions[sketch.direction].icon} title={isGroup && !draft.group ? "Insérer un groupe de sécurité" : inWords(sketch)} confirmation={draft.isNew ? "Ajouter" : "Enregistrer"} isReady={!!rule && !query} width={620} close={close} confirm={() => rule && confirm(rule)}>
      {isGroup ? <ChoiceLines label="Groupe" lines={(context.groups ?? []).map(group => ({ value: group.name, title: group.name, detail: groupSummary(group) }))} value={draft.group} set={group => change({ group })} /> : (
        <>
          <div className={styles.between}>
            {/* What is only handed on is dropped without a word, or goes on. */}
            <span title={verdictHelp}><Segments label="Décision" choices={allVerdicts.filter(verdict => direction !== "forward" || verdict !== "REJECT").map(verdict => ({ value: verdict, title: verdicts[verdict].verb }))} value={verdict} choose={verdict => change({ verdict })} /></span>
            <Segments label="Sens" choices={(["in", "out", ...(context.canForward || direction === "forward" ? ["forward" as const] : [])] as const).map(direction => ({ value: direction, title: directions[direction].title }))} value={direction} choose={direction => setDraft(turned(draft, direction))} />
          </div>
          <ServicePicker services={context.services} draft={draft} change={change} query={query} setQuery={setQuery} />
          {matter.is === "own" && <OwnPorts draft={draft} change={change} />}
          {place(true)}
        </>
      )}
      {extras.filter(extra => shown.includes(extra) && isOffered(extra)).map(extra => editors[extra]())}
      {missing.length > 0 && <div className={styles.chips}>{missing.map(extra => <Chip key={extra} icon={Plus} title={titleOf(extra, draft)} choose={() => setShown([...shown, extra])} />)}</div>}
    </Sheet>
  );
}

/** One of a few things to choose, or to add, with its symbol. */
export const Chip = ({ icon: Icon, title, help, isChosen, choose }: { icon: LucideIcon; title: string; help?: string; isChosen?: boolean; choose: () => void }) => (
  <button type="button" title={help} {...(isChosen === undefined ? {} : { "aria-pressed": isChosen })} onClick={choose}><Icon size={13} strokeWidth={2.2} aria-hidden />{title}</button>
);

/** A service to choose, with the ports it stands for. */
export const ServiceTile = ({ icon: Icon, title, detail, isChosen, choose, mark }: { icon: LucideIcon; title: string; detail: string; isChosen: boolean; choose: () => void; mark?: ReactNode }) => (
  <button type="button" aria-pressed={isChosen} onClick={choose}>
    <Icon size={16} strokeWidth={1.9} aria-hidden />
    <span>
      <b>{title}</b>
      {detail && <small>{detail}</small>}
    </span>
    {mark}
  </button>
);

/** A ready-made service, found by its name, by what it is for or by its port. Or ports of one's own. */
function ServicePicker({ services, draft, change, query, setQuery }: DraftProps & { services: Service[]; query: string; setQuery: (query: string) => void }) {
  const { matter } = draft, found = matchingServices(services, query);
  // A number that is the port of nothing known is still a port.
  const isOwnPort = /\d/.test(query) && !flawIn(() => portsInRule(query));
  const choose = (matter: Matter) => {
    change({ matter, ...(matter.is === "own" && query ? { transport: "tcp", ports: query } : {}) });
    setQuery("");
  };
  // The usual ones, and the one that is chosen when it is not among them.
  const name = matter.is === "service" ? matter.name : "", offered = !name || usualServices.some(service => service.name === name) ? usualServices : [...usualServices.slice(0, -1), services.find(service => service.name === name) ?? serviceNamed(name)];
  const line = (Icon: LucideIcon, title: string, words: string, ports: string, matter: Matter) => <button key={title} type="button" onClick={() => choose(matter)}><Icon size={15} strokeWidth={1.9} aria-hidden /><b>{title}</b><span>{words}</span><span>{ports}</span></button>;
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
      <TextField
        label="Rechercher un service" value={query} set={setQuery} placeholder={`Rechercher parmi ${services.length} services, par nom ou par port`}
        onKeyDown={event => {
          if (event.key !== "Enter" || !query) return;
          event.preventDefault();
          if (found[0]) choose({ is: "service", name: found[0].name });
          else if (isOwnPort) choose({ is: "own" });
        }}
      />
      {query ? (
        <div className={styles.found}>
          {found.map(service => line(serviceIcon(service), service.name, service.words, service.ports, { is: "service", name: service.name }))}
          {isOwnPort ? line(SlidersHorizontal, `Port ${query}`, "Sur mesure", `TCP ${query}`, { is: "own" }) : !found.length && <p style={{ padding: 10, color: "var(--secondary)" }}>Aucun service de ce nom</p>}
        </div>
      ) : (
        <div className={styles.services}>
          {offered.map(service => <ServiceTile key={service.name} icon={serviceIcon(service)} title={service.name} detail={service.ports} isChosen={service.name === name} choose={() => choose({ is: "service", name: service.name })} />)}
          <ServiceTile icon={SlidersHorizontal} title="Sur mesure" detail="Protocole et ports" isChosen={matter.is === "own"} choose={() => choose({ is: "own" })} />
        </div>
      )}
    </div>
  );
}

const transports: { value: Transport; title: string }[] = [{ value: "tcp", title: "TCP" }, { value: "udp", title: "UDP" }, { value: "icmp", title: "ICMP" }, { value: "all", title: "Tous" }, { value: "other", title: "Autre" }];

/** The protocol and the ports, for what has no name. */
function OwnPorts({ draft, change }: DraftProps) {
  const isOther = draft.transport === "other", detail = hasMessages(draft)
    ? <Picker label="Message ICMP" value={draft.message} set={message => change({ message })} choices={messageKinds(isOther)} width="100%" />
    : hasPorts(draft) && <CheckedField label="Ports" value={draft.ports} set={ports => change({ ports })} placeholder="Tous, ou 80,443 ou 8000:8100" flaw={flawIn(() => portsInRule(draft.ports))} />;
  return (
    <div style={{ display: "grid", gridTemplateColumns: "auto minmax(0, 1fr)", gap: 8, alignItems: "start" }}>
      <Segments label="Protocole" choices={transports} value={draft.transport} choose={transport => change({ transport })} />
      {isOther ? <CheckedField label="Protocole" value={draft.otherTransport} set={otherTransport => change({ otherTransport })} placeholder="gre, sctp, 47…" flaw={draft.otherTransport ? flawIn(() => checkedTransport(draft)) : undefined} /> : detail}
      {isOther && detail && <div style={{ gridColumn: "1 / -1" }}>{detail}</div>}
    </div>
  );
}

/** Somewhere a rule can speak of without an address being typed. Names of the machine first, then those of the whole server. */
function placesIn({ localNetwork, book }: RuleContext): { icon: LucideIcon; title: string; text: string | undefined }[] {
  const names = ({ aliases, sets }: Pick<Firewall, "aliases" | "sets">, scope: string) => [...aliases.map(({ name }) => ({ icon: Tag, title: name, text: scope + name })), ...sets.map(({ name }) => ({ icon: SquareStack, title: name, text: `+${scope}${name}` }))];
  return [{ icon: Globe, title: "Partout", text: undefined }, ...(localNetwork ? [{ icon: House, title: "Réseau local", text: localNetwork }] : []), ...names(book.own, ""), ...names(book.shared, "dc/")];
}

/** Where from, or where to: anywhere, the local network, a name people have given, or an address typed by hand. @param text nothing for anywhere @param remove for one that has been added, and can go */
function PlacePicker({ title, text, set, context, remove }: { title: string; text: string | undefined; set: (text: string | undefined) => void; context: RuleContext; remove: (() => void) | undefined }) {
  const places = placesIn(context), current = text === undefined ? undefined : context.book.spelled(text), isTyped = !places.some(place => place.text === current);
  return (
    <div style={{ position: "relative" }}>
      <Titled title={title}>
        <div className={styles.chips}>
          {places.map(place => <Chip key={place.text ?? ""} icon={place.icon} title={place.title} help={place.text ?? place.title} isChosen={place.text === current} choose={() => set(place.text)} />)}
          <Chip icon={Pencil} title="Autre adresse" isChosen={isTyped} choose={() => !isTyped && set("")} />
        </div>
        {isTyped && <CheckedField label={title} value={text ?? ""} set={set} placeholder="192.168.1.0/24, 10.0.0.1-10.0.0.9…" flaw={text ? flawIn(() => addressInRule(text)) : undefined} autoFocus={!text} />}
      </Titled>
      {remove && <span style={{ position: "absolute", top: -6, right: 0 }}><IconButton icon={X} label="Enlever" isFilled={false} onClick={remove} /></span>}
    </div>
  );
}
