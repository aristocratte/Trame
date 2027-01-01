import { AppWindow, Archive, Calendar, Check, ChevronRight, CircleAlert, Copy, Cpu, HardDrive, Hash, Lock, type LucideIcon, MapPin, MemoryStick, Network, Power, Puzzle, User } from "lucide-react";
import { type ReactNode, useEffect, useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { ago, amountOf, brief, coarse, fullDay, precise } from "../../design/format.ts";
import { Gauge } from "../../design/Gauge.tsx";
import { Block, Explanation, Fact } from "../../design/parts.tsx";
import { HistoryBlock } from "../../history/HistoryBlock.tsx";
import { useHistory } from "../../history/history.ts";
import type { Metric } from "../../history/metric.ts";
import { KeyFigures } from "../../overview/KeyFigure.tsx";
import { readingMachineHistory } from "../../proxmox/calls.ts";
import { isTight, loadOf, share } from "../../proxmox/cluster.ts";
import { cardsOf } from "../../proxmox/configuration/cards.ts";
import { disksOf, isCloudInit } from "../../proxmox/configuration/disks.ts";
import { cardSettings } from "../../proxmox/configuration/cards.ts";
import { settings, virtual } from "../../proxmox/configuration/settings.ts";
import { askGuest, type GuestReport } from "../../proxmox/guest.ts";
import type { Span } from "../../proxmox/history.ts";
import { attempt } from "../../servers/link.ts";
import { remembered, useStore } from "../../store.ts";
import { lasted, updated } from "../../tasks/task.ts";
import { failureOfTask, taskWords } from "../../words/tasks.ts";
import { useMachine } from "../context.ts";
import { machineFigure, silenceOf } from "../figure.ts";
import { configurationOf, failureOf, valueOf } from "../file.ts";
import styles from "../machine.module.css";
import { MarkOf } from "../marks.tsx";
import type { MachineTab } from "../tabs.ts";
import { birthOf, cardWords, dataDisks, diskWords, memoryWords, processorWords, systemName } from "../words.ts";
import { NotesBlock } from "./NotesBlock.tsx";
import { PoolProperty } from "./PoolProperty.tsx";

const chosen = remembered<Metric>("machine.metric", "processor");

/** How a machine is, at a glance: what it takes, what it is, what it is for and what has been done to it. */
export function MachineSummary() {
  const { session, machine, state } = useMachine(), { link } = session, [span, setSpan] = useState<Span>("hour"), metric = useStore(chosen);
  const history = useHistory(`${link.server} machine ${machine.id} ${!!loadOf(machine)}`, asked => readingMachineHistory(link, machine, asked), span), inside = useInside();
  return (
    <>
      <KeyFigures figureOf={metric => machineFigure(metric, machine, history.lastHour, Date.now() / 1000)} chosen={metric} choose={chosen.set} />
      <div className={styles.pair} style={{ alignItems: "stretch" }}>
        <HistoryBlock metric={metric} history={history} span={span} chooseSpan={setSpan} silence={silenceOf(machine)} />
        <Properties inside={inside} />
      </div>
      <div className={styles.pair}>
        <div className={styles.column}>
          {typeof inside === "object" && inside.fileSystems.length > 0 && <FileSystems report={inside} />}
          <LatestTasks />
        </div>
        {/* Why they cannot be read is said above. */}
        {!failureOf(state.setup) && <NotesBlock key={machine.id} />}
      </div>
    </>
  );
}

/** What is known of the inside of a machine that is on. `silent`: its agent is expected, and does not answer. */
type Inside = "unknown" | "silent" | GuestReport;

/** Looks again every minute. */
function useInside(): Inside {
  const { session, machine, state } = useMachine(), [inside, setInside] = useState<Inside>("unknown");
  // For a virtual machine, only its agent can say what is inside.
  const hasSomebody = machine.state.is === "running" && (machine.kind === "container" || valueOf(state.setup)?.current.get(virtual.usesGuestAgent) === true);
  useEffect(() => {
    setInside("unknown");
    if (!hasSomebody) return;
    let timer: ReturnType<typeof setTimeout>, isOver = false, patience = (loadOf(machine)?.uptime ?? 0) < 120 ? 12 : 0;
    const look = async () => {
      const answer = await attempt(() => askGuest(session.link, machine));
      if (isOver) return;
      // A system that has just started takes a while to get to its agent.
      const isEarly = "value" in answer && !answer.value && patience-- > 0;
      if ("value" in answer && !isEarly) setInside(answer.value ?? "silent");
      timer = setTimeout(look, isEarly ? 10_000 : 60_000);
    };
    void look();
    return () => {
      isOver = true;
      clearTimeout(timer);
    };
  }, [session, machine.id, hasSomebody]);
  return inside;
}

/** One fact about a machine. It leads to where that is set, when it can be. */
export function Property({ icon, title, options = [], open, help, children }: { icon: LucideIcon; title: string; options?: string[]; open?: () => void; help?: string | undefined; children: ReactNode }) {
  const { state } = useMachine(), marked = options.find(option => option in state.edits) ?? options[0];
  const fact = <Fact icon={icon} title={title} {...(help ? { help } : {})}>{children}{marked && <MarkOf of={marked} />}</Fact>;
  if (!open) return <div className={styles.property}>{fact}</div>;
  return (
    <button type="button" className={styles.property} onClick={open}>
      {fact}
      <ChevronRight size={13} strokeWidth={2.2} aria-hidden />
    </button>
  );
}

/** What the machine is. Each line leads to where it is set. */
function Properties({ inside }: { inside: Inside }) {
  const { session, known, machine, state, open } = useMachine(), { kind } = machine, configuration = configurationOf(state), failure = failureOf(state.setup), isRead = valueOf(state.setup) !== undefined;
  const cards = cardsOf(configuration, kind), disks = dataDisks(configuration), report = typeof inside === "object" ? inside : undefined, backups = valueOf(state.backups), born = birthOf(configuration);
  const show = (tab: MachineTab, setting?: string) => () => open({ is: "machine", id: machine.id, tab, ...(setting ? { setting } : {}) });

  const addresses = known.addresses[machine.id], written = cards.map(({ address }) => address).filter(address => address && address !== "dhcp").map(address => address.split("/")[0]!), shown = addresses?.length ? addresses : written;
  // Nobody but the agent inside knows the address of a virtual machine.
  const needsAgent = kind === "virtualMachine" && !!loadOf(machine) && addresses?.length === 0, [card] = cards;
  const showAddress = needsAgent ? show("options", virtual.usesGuestAgent.id) : card && disksOf(configuration).some(isCloudInit) ? show("options", cardSettings.address(card.slot, kind).id) : show("hardware", card && cardSettings.bridge(card.slot).id);
  return (
    <Block title="Propriétés">
      <dl>
        {failure ? <div style={{ paddingBottom: 10 }}><Explanation>{failure}</Explanation></div> : (
          <>
            <Property icon={MapPin} title="Adresse" open={showAddress} help={needsAgent && !shown.length ? "Seul l’agent invité peut la donner" : undefined}>
              {shown.length ? <span className={styles.lines}>{shown.map(address => <CopyText key={address} text={address} />)}</span> : isRead && addresses && <span style={{ color: "var(--secondary)" }}>{!loadOf(machine) && cards.some(({ address }) => address === "dhcp") ? "Par DHCP" : "Inconnue"}</span>}
            </Property>
            <Property icon={AppWindow} title="Système" options={["ostype"]} open={show("options", settings.system.id)} help={report?.kernel && `Noyau ${report.kernel}`}>
              {/* Nobody says `GNU/Linux`. */}
              {report?.system?.replace("GNU/Linux ", "") ?? systemName(configuration)}
            </Property>
            <Property icon={Cpu} title="Processeur" options={["cores", "sockets", "cpu", "cpulimit"]} open={show("hardware", settings.cores.id)}>{isRead && processorWords(configuration, kind)}</Property>
            <Property icon={MemoryStick} title="Mémoire" options={["memory", "swap", "balloon"]} open={show("hardware", settings.memory.id)}>{isRead && memoryWords(configuration, kind, report?.swap)}</Property>
            <Property icon={HardDrive} title={disks.length > 1 ? "Disques" : "Disque"} options={disks.map(({ slot }) => slot)} open={show("hardware", disks[0]?.slot)}>{isRead && diskWords(configuration)}</Property>
            <Property icon={Network} title="Réseau" options={cards.map(({ slot }) => slot)} open={show("hardware", card?.slot)}>
              {isRead && <span className={styles.lines}>{cards.length ? cards.map(card => <span key={card.slot}>{cardWords(card)}</span>) : "Aucune carte"}</span>}
            </Property>
            <Property icon={Power} title="Démarrage" options={["onboot"]} open={show("options", settings.startsAtBoot.id)}>{isRead && (configuration.get(settings.startsAtBoot) ? "Avec le serveur" : "À la main")}</Property>
            <Property icon={Lock} title="Protection" options={["protection"]} open={show("options", settings.isProtected.id)}>{isRead && (configuration.get(settings.isProtected) ? "Suppression bloquée" : "Aucune")}</Property>
            {kind === "virtualMachine" && (
              <Property icon={Puzzle} title="Agent invité" options={["agent"]} open={show("options", virtual.usesGuestAgent.id)} help={inside === "silent" ? "qemu-guest-agent doit être installé et lancé dans la machine" : undefined}>
                {inside === "silent" ? <span style={{ color: "var(--warning)" }}>Ne répond pas</span> : isRead && (configuration.get(virtual.usesGuestAgent) ? "Activé" : "Désactivé")}
              </Property>
            )}
            {!!report?.sessions.length && (
              <Property icon={User} title={report.sessions.length > 1 ? "Connectés" : "Connecté"}>
                <span className={styles.lines}>{report.sessions.map(({ user, since }) => <span key={`${user} ${since}`}>{`${user}, depuis ${coarse(Date.now() / 1000 - since)}`}</span>)}</span>
              </Property>
            )}
          </>
        )}
        <Property icon={Archive} title="Sauvegarde" open={show("backups")}>
          {backups && (backups[0]?.volume.createdAt ? `${brief(backups[0].volume.createdAt)}, ${ago(backups[0].volume.createdAt)}` : <span style={{ color: "var(--warning)" }}>Aucune</span>)}
          {failureOf(state.backups) && <span style={{ color: "var(--secondary)" }}>Inconnue</span>}
        </Property>
        <PoolProperty session={session} machine={machine} />
        {born !== undefined && <Property icon={Calendar} title="Création">{fullDay(born)}</Property>}
        <Property icon={Hash} title="Identifiant" open={() => open({ is: "server" })}>{`${machine.id} sur ${machine.node}`}</Property>
      </dl>
    </Block>
  );
}

/** Something people paste elsewhere. */
export function CopyText({ text }: { text: string }) {
  const [isCopied, setCopied] = useState(false), Mark = isCopied ? Check : Copy;
  return (
    <span
      role="button" tabIndex={0} title="Copier" className={styles.copy}
      onClick={event => { event.stopPropagation(); void navigator.clipboard.writeText(text).then(() => { setCopied(true); setTimeout(() => setCopied(false), 1400); }); }}
    >
      <span>{text}</span>
      <Mark size={12} strokeWidth={2} aria-hidden />
    </span>
  );
}

/** How full the disks of a virtual machine are, as its system sees them. */
const FileSystems = ({ report }: { report: GuestReport }) => (
  <Block title="Espace disque">
    <div className={styles.systems}>
      {report.fileSystems.map(({ path, kind, usage }) => (
        <div key={path} title={kind}>
          <div>
            <b>{path}</b>
            <span>{amountOf(usage.used, usage.total)}</span>
          </div>
          <Gauge reading={share(usage)} color={isTight(usage) ? "var(--warning)" : "var(--disk)"} />
        </div>
      ))}
    </div>
  </Block>
);

/** The last things done to the machine, and how they went. What the server says all the time shows one from its start. */
function LatestTasks() {
  const { known, machine, state, open } = useMachine(), failure = failureOf(state.tasks), tasks = valueOf(state.tasks) && updated(valueOf(state.tasks)!, known.tasks.filter(({ subject }) => subject === String(machine.id)));
  const show = (task?: string) => open({ is: "machine", id: machine.id, tab: "tasks", ...(task ? { task } : {}) });
  return (
    <Block title="Dernières tâches" actions={<Button weight="quiet" style={{ marginRight: -12 }} onClick={() => show()}>Tout voir</Button>}>
      {failure && <Explanation>{failure}</Explanation>}
      {tasks?.length === 0 && <span style={{ color: "var(--secondary)" }}>Aucune tâche pour l’instant</span>}
      <div className={styles.tasks}>
        {tasks?.slice(0, 5).map(task => {
          const failure = failureOfTask(task);
          return (
            <button key={task.id} type="button" onClick={() => show(task.id)}>
              {!task.outcome ? <span className={styles.mark} role="img" aria-label="En cours" /> : failure ? <CircleAlert size={14} strokeWidth={2.4} color="var(--danger)" aria-label="Échouée" /> : <Check size={14} strokeWidth={2.6} color="var(--good)" aria-label="Réussie" />}
              <b>{taskWords(task.kind).title}</b>
              <span>{precise(task.startedAt)}</span>
              <span>{lasted(task) ?? "en cours"}</span>
              {failure && <small>{failure}</small>}
            </button>
          );
        })}
      </div>
    </Block>
  );
}
