import { ArrowDownToLine, Check, ChevronDown, ChevronUp, CircleArrowDown, CircleCheck, Copy, Cpu, Group, Lock, Package, PackageOpen, Plus, RotateCw, Search, Server, ShieldAlert, TriangleAlert } from "lucide-react";
import { type CSSProperties, useEffect, useState } from "react";
import type { Stage } from "../../consoles/call.ts";
import { HostTerminal } from "../../consoles/HostTerminal.tsx";
import { Button } from "../../design/buttons.tsx";
import { Advanced, IconButton, Switch, TextField } from "../../design/controls.tsx";
import { ago, fullDay } from "../../design/format.ts";
import { Anchored, NativeMenu, type Question, QuestionPopover } from "../../design/overlays.tsx";
import { Block, Empty, Explanation, Fact, ListRow } from "../../design/parts.tsx";
import { failureOf, type Reading, valueOf } from "../../machines/file.ts";
import { RefusalNotice } from "../../machines/marks.tsx";
import { FigureTile } from "../../overview/KeyFigure.tsx";
import { addSource, type Changelog, type Family, isCeph, isKernel, leaveSubscription, reportOf, type Software, type Sources, turnSource } from "../../proxmox/updates.ts";
import { shortVersion } from "../../proxmox/debian.ts";
import { Store, useStore } from "../../store.ts";
import { commandQuestion, machinesOn } from "../commands.ts";
import { useHost } from "../host.ts";
import { HostFrame } from "../HostFrame.tsx";
import { type Inspection, keyOf, UpdatesDesk } from "./desk.ts";
import styles from "./updates.module.css";
import { familyDetail, familyWords, flawsOf, mainComponents, matches, offerTitle, type Restart, restartFor, sourceDetail, sourceTitle, sourceWarnings, stepOf, type Subject, troubleIn } from "./words.ts";

const nobody = new Store<Stage>("connecting");

/** The packages of a host: those that can be updated, what for, and where they come from. */
export function UpdatesPage() {
  const { session, node } = useHost(), desk = UpdatesDesk.of(session, node), call = useStore(session.consoles.shell(node, "upgrade")), stage = useStore(call?.stage ?? nobody);
  return call ? <InstallationPage desk={desk} stage={stage} /> : <UpdatesOverview desk={desk} />;
}

/** The terminal where Proxmox installs the updates, and asks what has to be asked. It goes on when the page is left. */
function InstallationPage({ desk, stage }: { desk: UpdatesDesk; stage: Stage }) {
  const { session, node } = useHost(), families = valueOf(useStore(desk.state).families) ?? [], isOpen = stage === "live" || stage === "connecting", [question, ask] = useState<Question>();
  // The way most people reach a server at home is updated with the rest.
  const cutsTheLine = isOpen && families.some(family => family.some(({ name }) => name === "tailscale"));
  const close = () => ask({ text: "Fermer le terminal\u00A0?", consequence: "Si l’installation n’est pas finie, elle s’arrête au milieu et le serveur peut rester bancal. Elle est finie quand le terminal attend une commande.", confirmation: "Fermer", perform: desk.leaveInstallation });
  return (
    <HostFrame section="updates" isFilled state={isOpen ? { text: "Installation", tint: "var(--accent)" } : { text: "Installation terminée", tint: "var(--good)" }} facts={cutsTheLine ? ["Le terminal se fige quelques secondes quand Tailscale redémarre"] : []} commands={
      isOpen ? <Anchored>{(anchor, hook) => <><Button style={hook} onClick={close}>Fermer…</Button><QuestionPopover anchor={anchor} question={question} close={() => ask(undefined)} /></>}</Anchored> : <Button onClick={desk.leaveInstallation}>Revenir aux mises à jour</Button>
    }><HostTerminal session={session} node={node} program="upgrade" /></HostFrame>
  );
}

function UpdatesOverview({ desk }: { desk: UpdatesDesk }) {
  const { cluster, node } = useHost(), { families: reading, sources: sourcesReading, software: softwareReading, lastSearch, changelogs, inspection, hasSubscription, work, refusal } = useStore(desk.state), families = valueOf(reading), sources = valueOf(sourcesReading), software = valueOf(softwareReading);
  const [subject, setSubject] = useState<Subject>("all"), [question, ask] = useState<Question>(), trouble = sources && troubleIn(sources, hasSubscription), isBusy = !!work, flaws = (family: Family) => flawsOf(valueOf(changelogs[keyOf(family)])), all = families ?? [], flawed = all.filter(family => flaws(family).length), restart = restartFor(all, software);
  useEffect(() => void desk.load(), [desk]);
  useEffect(() => {
    if (!isBusy && all.length) void desk.readChangelogs();
    return desk.leave;
  }, [desk, isBusy, all.map(keyOf).join()]);
  const restartNow = () => ask({ ...commandQuestion("restart", node, machinesOn(cluster.machines, node)), confirmation: "Redémarrer le serveur", perform: () => void desk.restart() }), failure = failureOf(reading);
  return (
    <HostFrame section="updates" state={work ? { text: `${work}…`, tint: "var(--accent)" } : undefined} commands={
      <>
        {restart.is === "awaited" && <Anchored>{(anchor, hook) => <><Button icon={RotateCw} style={hook} onClick={restartNow}>Redémarrer…</Button><QuestionPopover anchor={anchor} question={question} close={() => ask(undefined)} /></>}</Anchored>}
        <Button icon={Search} disabled={isBusy} onClick={() => void desk.search()}>Rechercher</Button>
        {/* The one thing to press is to settle what is in the way. */}
        {all.length > 0 && <Button weight={trouble ? "secondary" : "primary"} icon={ArrowDownToLine} disabled={isBusy} onClick={() => void desk.install()}>Installer</Button>}
      </>
    }>
      {refusal && <RefusalNotice dismiss={desk.dismiss}>{refusal}</RefusalNotice>}
      {trouble && <div inert={isBusy}><TroubleBlock desk={desk} trouble={trouble} /></div>}
      {failure && <Explanation>{failure}</Explanation>}
      {families && (
        <>
          <Figures count={all.reduce((sum, family) => sum + family.length, 0)} lastSearch={lastSearch} flawed={flawed} flawCount={new Set(flawed.flatMap(flaws)).size} inspection={inspection} restart={restart} subject={subject} set={setSubject} />
          {all.length ? <UpdateList desk={desk} changelogs={changelogs} families={subject === "flaws" ? flawed : subject === "restart" ? all.filter(family => family.some(isKernel)) : all} /> : <Block title="Paquets"><Empty icon={CircleCheck} text="Tout est à jour" /></Block>}
          {sources ? <div inert={isBusy}><SourcesBlock desk={desk} sources={sources} /></div> : failureOf(sourcesReading) && <Block title="Sources"><Explanation>{failureOf(sourcesReading)!}</Explanation></Block>}
          {software && <VersionsBlock software={software} />}
        </>
      )}
    </HostFrame>
  );
}

/** Said first when it is so: nothing else works until it is settled. */
function TroubleBlock({ desk, trouble }: { desk: UpdatesDesk; trouble: "subscriptionMissing" | "noProxmox" }) {
  const { session: { link }, node } = desk, [title, detail, remedy, settle] = trouble === "subscriptionMissing" ? ["Une source demande un abonnement", "Sans lui, toutes les recherches échouent", "Passer à la source sans abonnement", () => leaveSubscription(link, node)] as const
    : ["Aucune source de Proxmox n’est allumée", "Seul Debian est encore mis à jour", "Ajouter la source sans abonnement", () => addSource(link, node, "no-subscription")] as const;
  return <Block title="À régler"><ListRow icon={Lock} tint="var(--warning)" title={title} detail={detail}><Button weight="primary" onClick={() => void desk.ask(settle)}>{remedy}</Button></ListRow></Block>;
}

type FigureProps = { count: number; lastSearch: number | undefined; flawed: Family[]; flawCount: number; inspection: Inspection; restart: Restart; subject: Subject; set: (subject: Subject) => void };
/** The three things worth knowing about the updates. Pressing one only leaves the packages it is about. */
function Figures({ count, lastSearch, flawed, flawCount, inspection, restart, subject, set }: FigureProps) {
  const names = [...new Set(flawed.map(family => familyWords(family).title))], tile = (own: Subject) => ({ isChosen: subject === own, choose: () => set(own) });
  const flaws = names.length ? { value: String(flawCount), note: names.length > 3 ? `${names.slice(0, 2).join(", ")} et ${names.length - 2} autres` : names.join(", ") } : inspection === "over" ? { value: "Aucune", note: "Rien d’urgent" } : inspection === "stuck" ? { value: "Inconnues", note: "Les changements n’arrivent pas" } : { value: "…", note: "Lecture des changements" };
  const restarting = restart.is === "needless" ? { value: "Inutile", note: "Le noyau ne change pas" } : restart.is === "later" ? { value: "À prévoir", note: `Pour le noyau ${restart.kernel}` } : { value: "En attente", note: `Le noyau ${restart.kernel} est installé` };
  return (
    <div className={styles.figures}>
      <FigureTile title="Mises à jour" icon={CircleArrowDown} value={count ? String(count) : "Aucune"} note={lastSearch ? `Dernière recherche ${ago(lastSearch)}` : "Jamais recherchées"} share="none" color={count ? "var(--accent)" : "var(--good)"} {...tile("all")} />
      <FigureTile title="Failles corrigées" icon={ShieldAlert} {...flaws} share={typeof inspection === "number" && count ? inspection : "none"} color={inspection !== "over" ? "var(--accent)" : flawCount ? "var(--danger)" : "var(--good)"} {...tile("flaws")} />
      <FigureTile title="Redémarrage" icon={RotateCw} {...restarting} share="none" color={restart.is === "needless" ? "var(--good)" : "var(--warning)"} {...tile("restart")} />
    </div>
  );
}

const few = 8;
/** The packages that can be updated, by whoever makes them. A long list only shows its beginning until the rest is wanted. */
function UpdateList({ desk, families, changelogs }: { desk: UpdatesDesk; families: Family[]; changelogs: Record<string, Reading<Changelog>> }) {
  const [text, setText] = useState(""), [opened, open] = useState<string>(), /** The makers whose list is shown to its end. */ [whole, setWhole] = useState<string[]>([]), shown = families.filter(family => matches(family, text));
  // Proxmox, then the largest.
  const makers = [...Map.groupBy(shown, ([{ origin }]) => origin)].sort(([a, those], [b, others]) => Number(b === "Proxmox") - Number(a === "Proxmox") || others.length - those.length || (a < b ? -1 : 1));
  const toggle = (family: Family) => {
    const key = keyOf(family);
    open(opened === key ? undefined : key);
    if (opened !== key && !valueOf(changelogs[key])) void desk.readChangelog(family);
  };
  return (
    <Block title="Paquets" count={shown.reduce((sum, family) => sum + family.length, 0)} actions={<TextField label="Chercher un paquet" value={text} set={setText} placeholder="Chercher" style={{ width: 200 }} />}>
      {!shown.length && <Empty icon={Package} text={text ? "Aucun paquet ne s’appelle ainsi" : "Aucun paquet"} />}
      {shown.length > 0 && (
        <div>
          {makers.map(([maker, own]) => {
            const isWhole = whole.includes(maker) || !!text || own.length <= few + 1;
            return (
              <div key={maker} className={styles.maker}>
                <h3>{maker || "Autres"}</h3>
                <div>{(isWhole ? own : own.slice(0, few)).map(family => <UpdateRow key={keyOf(family)} family={family} changelog={changelogs[keyOf(family)]} isOpen={opened === keyOf(family)} toggle={() => toggle(family)} />)}</div>
                {!isWhole && <Button weight="quiet" onClick={() => setWhole([...whole, maker])}>{`Voir les ${own.length - few} autres`}</Button>}
              </div>
            );
          })}
        </div>
      )}
    </Block>
  );
}
function UpdateRow({ family, changelog, isOpen, toggle }: { family: Family; changelog: Reading<Changelog>; isOpen: boolean; toggle: () => void }) {
  const { title, icon } = familyWords(family), { length } = flawsOf(valueOf(changelog)), step = stepOf(family);
  return (
    <>
      <ListRow icon={icon} {...(length ? { tint: "var(--danger)" } : {})} title={title} detail={familyDetail(family)}>
        {length > 0 && <span className={styles.flaws}>{length === 1 ? "1 faille" : `${length} failles`}</span>}
        <span className={styles.step} title={step}>{step}</span>
        <IconButton icon={isOpen ? ChevronUp : ChevronDown} label={isOpen ? "Replier" : "Ce qui change"} isFilled={false} onClick={toggle} />
      </ListRow>
      {isOpen && <Changes reading={changelog} />}
    </>
  );
}
/** What has changed in a package since the one that is installed, in the words of its authors. */
function Changes({ reading }: { reading: Reading<Changelog> }) {
  const failure = failureOf(reading), entries = valueOf(reading);
  return (
    <div className={styles.changes}>
      {failure ? <Explanation>{failure}</Explanation> : !entries ? "Lecture…" : !entries.length ? "Rien n’a changé\u00A0: le même paquet, construit à nouveau" : entries.map(({ version, date, changes }) => (
        <div key={version}><h4>{shortVersion(version)}{date && <small>{fullDay(date)}</small>}</h4>{changes.map(({ depth, text }, index) => <p key={index} data-depth={depth}>{text}</p>)}</div>
      ))}
    </div>
  );
}

/** Where the packages come from. A source is switched on and off in place. */
function SourcesBlock({ desk, sources }: { desk: UpdatesDesk; sources: Sources }) {
  const { session: { link }, node } = desk, missing = sources.offers.filter(({ isOn }) => isOn === undefined), { skipped } = sources;
  return (
    <Block title="Sources" count={sources.sources.filter(({ isOn }) => isOn).length} actions={missing.length > 0 && (
      <>
        <Button icon={Plus} popoverTarget="add-source" style={{ anchorName: "--add-source" } as CSSProperties}>Ajouter</Button>
        <NativeMenu id="add-source" anchor="--add-source" families={[missing.map(offer => ({ title: offerTitle(offer), icon: isCeph(offer) ? Group : Server, choose: () => void desk.ask(() => addSource(link, node, offer.handle)) }))]} />
      </>
    )}>
      <div>
        {sources.unreadable.map(({ path, reason }) => <Explanation key={path}>{`${path}\u00A0: ${reason}`}</Explanation>)}
        {sources.sources.map(source => {
          const warnings = sourceWarnings(source), title = sourceTitle(source);
          return (
            <ListRow key={`${source.file} ${source.index}`} icon={warnings.length ? TriangleAlert : PackageOpen} {...(source.isOn ? { tint: warnings.length ? "var(--warning)" : "var(--good)" } : {})} title={title} detail={warnings.join(". ") || sourceDetail(source)}>
              <span title={`${source.file}\n${sourceDetail(source)}`}><Switch label={title} isOn={source.isOn} set={isOn => void desk.ask(() => turnSource(link, node, source, isOn, sources))} /></span>
            </ListRow>
          );
        })}
        {skipped.length > 0 && <small title={skipped.join("\n")} style={{ color: "var(--secondary)" }}>{skipped.length === 1 ? "1 fichier ignoré à cause de son nom" : `${skipped.length} fichiers ignorés à cause de leur nom`}</small>}
      </div>
    </Block>
  );
}

/** The versions of what Proxmox is made of: those people ask for first, and all of them to paste in a question. */
function VersionsBlock({ software }: { software: Software }) {
  const [isCopied, setCopied] = useState(false), report = reportOf(software), { components, runningKernel } = software;
  useEffect(() => {
    const timer = isCopied ? setTimeout(() => setCopied(false), 1_400) : undefined;
    return () => clearTimeout(timer);
  }, [isCopied]);
  return (
    <Block title="Versions installées" actions={<Button icon={isCopied ? Check : Copy} onClick={() => void navigator.clipboard.writeText(report).then(() => setCopied(true))}>{isCopied ? "Copié" : "Tout copier"}</Button>}>
      <dl className={styles.facts}>
        {runningKernel && <Fact icon={Cpu} title="Noyau">{runningKernel}</Fact>}
        {mainComponents.map(([name, title, icon]) => { const version = components.find(component => component.name === name)?.version; return version && <Fact key={name} icon={icon} title={title}>{shortVersion(version)}</Fact>; })}
      </dl>
      <Advanced><pre className={styles.report}>{report}</pre></Advanced>
    </Block>
  );
}
