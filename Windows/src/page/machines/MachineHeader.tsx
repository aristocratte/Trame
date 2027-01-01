import { Camera, Lock, Power, Timer, ZapOff } from "lucide-react";
import { type CSSProperties, useEffect, useState } from "react";
import { Button } from "../design/buttons.tsx";
import { Advanced, AnswerRow, NumberField, Switch } from "../design/controls.tsx";
import { coarse } from "../design/format.ts";
import { Anchored, MoreMenu, Popover, type Question, QuestionPopover } from "../design/overlays.tsx";
import overlays from "../design/overlays.module.css";
import { IconTile, ListRow, PageHeader, Rows } from "../design/parts.tsx";
import { loadOf } from "../proxmox/cluster.ts";
import { settings } from "../proxmox/configuration/settings.ts";
import { useStore } from "../store.ts";
import { counted } from "../words/french.ts";
import { machineIcon, reference, standing } from "../words/machines.ts";
import { CloneSheet } from "./commands/CloneSheet.tsx";
import { DeleteSheet } from "./commands/DeleteSheet.tsx";
import { MigrateSheet } from "./commands/MigrateSheet.tsx";
import { MonitorSheet } from "./commands/MonitorSheet.tsx";
import { type Command, commandAsked, commandWords, courseOf, mainCommands, type Obstacle, obstaclesTo, otherCommands, refusalOf, type Situation } from "./commands.ts";
import { type OnMachine, useMachine } from "./context.ts";
import { configurationOf, valueOf } from "./file.ts";
import { isShutdown, type Job, titleOf } from "./jobs.ts";
import { NewBackupSheet } from "./backups/NewBackupSheet.tsx";
import { NewSnapshotSheet } from "./snapshots/NewSnapshotSheet.tsx";

/** Which machine this is, how it is, and what can be done to it as a whole. */
export function MachineHeader() {
  const { known, cluster, machine } = useMachine(), running = known.jobs[machine.id], load = loadOf(machine), { text, tint } = standing(machine, cluster);
  const isWorking = running && !running.failure, color = running?.failure ? "var(--danger)" : isWorking ? "var(--accent)" : tint;
  return (
    <PageHeader
      tile={<IconTile icon={machineIcon(machine)} tint={color} side={42} />} title={machine.name}
      state={isWorking ? { text: `${titleOf(running.job)}…`, tint: "var(--accent)" } : { text, tint: tint ?? "var(--muted)" }}
      facts={[reference(machine), known.addresses[machine.id]?.[0], load && `Démarrée il y a ${coarse(load.uptime)}`, ...machine.tags]}
    >
      <Commands />
    </PageHeader>
  );
}

export const situationOf = ({ known, cluster, machine }: OnMachine): Situation => {
  const running = known.jobs[machine.id];
  return { machine, job: running && !running.failure ? running.job : undefined, hasOtherNode: cluster.nodes.length > 1 };
};

/** In words what is asked every day, in a menu everything else. */
function Commands() {
  const target = useMachine(), { known, machine } = target, situation = situationOf(target), running = known.jobs[machine.id], shutdown = situation.job && isShutdown(situation.job) ? running?.id : undefined;
  const [hanging, setHanging] = useState<number>(), [asked, setAsked] = useState<Command>();
  useEffect(() => {
    if (shutdown === undefined) return;
    // Most systems take less.
    const timer = setTimeout(() => setHanging(shutdown), 12_000);
    return () => clearTimeout(timer);
  }, [shutdown]);
  const wanted = useStore(commandAsked);
  useEffect(() => {
    if (!wanted) return;
    setAsked(wanted);
    commandAsked.set(undefined);
  }, [wanted]);
  // It has lasted for longer than it should, or has had all the time it was given.
  const main: Command[] = shutdown !== undefined && shutdown === hanging ? ["stop"] : running?.failure && isShutdown(running.job) && loadOf(machine) ? ["shutdown", "stop"] : mainCommands(situation);

  useEffect(() => {
    const press = (event: KeyboardEvent) => {
      if (!(event.ctrlKey || event.metaKey) || event.altKey || event.shiftKey || document.querySelector("dialog[open]")) return;
      const key = event.key.toLowerCase(), command = key === "r" ? main.find(command => commandWords[command].shortcut === "Ctrl R") : key === "d" ? "clone" : undefined;
      if (!command || refusalOf(command, situation)) return;
      event.preventDefault();
      setAsked(command);
    };
    window.addEventListener("keydown", press);
    return () => window.removeEventListener("keydown", press);
  });

  return (
    <Anchored>
      {(anchor, hook) => (
        <>
          {main.map(command => (
            <Button key={command} icon={commandWords[command].icon} weight={["start", "resume", "clone"].includes(command) ? "primary" : "secondary"} disabled={!!refusalOf(command, situation)} onClick={() => setAsked(command)}>
              {commandWords[command].title}
            </Button>
          ))}
          <span style={hook}>
            <MoreMenu
              label="Autres actions"
              families={otherCommands(situation).map(family => family.map(command => {
                const { title, icon, shortcut } = commandWords[command];
                return { title: "form" in courseOf(command, machine) ? `${title}…` : title, icon, shortcut, isOff: !!refusalOf(command, situation), isDangerous: command === "delete", choose: () => setAsked(command) };
              }))}
            />
          </span>
          <CommandRunner command={asked} anchor={anchor} done={() => setAsked(undefined)} />
        </>
      )}
    </Anchored>
  );
}

/** Carries a command out as soon as there is one: at once, after a question, or in a window. */
export function CommandRunner({ command, anchor, done }: { command: Command | undefined; anchor: string; done: () => void }) {
  const target = useMachine(), { session, machine, state, open } = target, course = command && courseOf(command, machine), obstacles = command ? obstaclesTo(command, machine, configurationOf(state), valueOf(state.snapshots)?.length) : [];
  const launch = (job: Job) => void session.launch(job, machine), isAtOnce = course && "job" in course && !course.question;
  useEffect(() => {
    if (!course || !("job" in course) || course.question) return;
    launch(course.job);
    done();
  }, [command]);
  if (!command || !course || isAtOnce) return null;

  const follow = (tab: "snapshots" | "backups") => () => open({ is: "machine", id: machine.id, tab });
  if ("form" in course) {
    switch (course.form) {
      // What comes out of these two is on a page of its own.
      case "takeSnapshot": return <NewSnapshotSheet close={done} started={follow("snapshots")} />;
      case "backUp": return <NewBackupSheet close={done} started={follow("backups")} />;
      case "clone": return <CloneSheet close={done} />;
      case "migrate": return <MigrateSheet close={done} />;
      case "delete": return <DeleteSheet close={done} />;
      case "openMonitor": return <MonitorSheet close={done} />;
    }
  }
  const question: Question = { text: course.question?.text ?? "", consequence: course.question?.consequence, confirmation: commandWords[command].title, perform: () => launch(course.job) };
  if (obstacles.length) return <Popover anchor={anchor} isOpen close={done} className={overlays.question}><Obstacles obstacles={obstacles} leave={done} /></Popover>;
  return command === "shutdown" ? <ShutdownQuestion text={question.text} anchor={anchor} close={done} launch={launch} /> : <QuestionPopover anchor={anchor} question={question} close={done} />;
}

/** Asks before a machine is shut down, and on what terms for whoever wants others than usual. */
function ShutdownQuestion({ text, anchor, close, launch }: { text: string; anchor: string; close: () => void; launch: (job: Job) => void }) {
  const { machine, state } = useMachine(), [delay, setDelay] = useState<number | null>(null), [cutsPower, setCutsPower] = useState(false);
  // Proxmox only looks at the startup order of a virtual machine.
  const usual = (machine.kind === "virtualMachine" && configurationOf(state).get(settings.shutdownDelay)) || 60;
  return (
    <Popover anchor={anchor} isOpen close={close} className={overlays.question}>
      <h2>{text}</h2>
      <div style={{ width: 294 }}>
        <Advanced>
          <div>
            <AnswerRow icon={Timer} title="Attendre au plus"><NumberField label="Attendre au plus" value={delay} set={setDelay} unit="s" min={1} max={86_400} placeholder={`${usual}\u00A0s`} width={92} /></AnswerRow>
            <AnswerRow icon={ZapOff} tint={cutsPower ? "var(--danger)" : undefined} title="Puis forcer l’arrêt" help="Comme si on coupait le courant : ce qui n’est pas encore écrit sur ses disques est perdu. Sinon elle reste allumée."><Switch label="Puis forcer l’arrêt" isOn={cutsPower} set={setCutsPower} /></AnswerRow>
          </div>
        </Advanced>
      </div>
      <footer>
        <Button onClick={close}>Annuler</Button>
        <Button weight="danger" autoFocus onClick={() => { close(); launch(delay === null && !cutsPower ? { is: "power", action: "shutdown" } : { is: "shutDown", delay, cutsPower }); }}>Éteindre</Button>
      </footer>
    </Popover>
  );
}

/** What stands in the way, each with the button that settles it. */
export function Obstacles({ obstacles, leave }: { obstacles: Obstacle[]; leave: () => void }) {
  const target = useMachine(), { session, machine, open } = target, situation = situationOf(target);
  const go = (subject: Parameters<typeof open>[0]) => () => { leave(); open(subject); };
  const showSnapshots = go({ is: "machine", id: machine.id, tab: "snapshots" }), warning = "var(--warning)";
  // A paused system cannot hear that it has to stop.
  const off: Command = machine.state.is === "paused" ? "stop" : "shutdown";
  return (
    <div style={{ width: 394 } as CSSProperties}>
      <Rows>
        {obstacles.map(obstacle => {
          switch (obstacle.is) {
            case "on": return (
              <ListRow key="on" icon={Power} tint={warning} title={situation.job && isShutdown(situation.job) ? "Extinction…" : "Elle est allumée"} detail="Proxmox demande qu’elle soit éteinte">
                <Button disabled={!!refusalOf(off, situation)} onClick={() => void session.launch({ is: "power", action: off }, machine)}>{commandWords[off].title}</Button>
              </ListRow>
            );
            case "protected": return <ListRow key="protected" icon={Lock} tint={warning} title="Elle est protégée" detail="Ses options empêchent la suppression"><Button onClick={go({ is: "machine", id: machine.id, tab: "options", setting: settings.isProtected.id })}>Voir le réglage</Button></ListRow>;
            case "snapshots": return <ListRow key="snapshots" icon={Camera} tint={warning} title={`Elle a ${counted(obstacle.count, "instantané")}`} detail="Un modèle n’en garde pas"><Button onClick={showSnapshots}>Voir</Button></ListRow>;
            case "needsSnapshot": return <ListRow key="needsSnapshot" icon={Camera} tint={warning} title="Il faut un instantané" detail="Le conteneur est en marche"><Button onClick={showSnapshots}>Voir les instantanés</Button></ListRow>;
          }
        })}
      </Rows>
    </div>
  );
}
