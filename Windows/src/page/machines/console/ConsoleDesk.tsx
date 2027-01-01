import { Cable, CornerDownLeft, Layers, Lock, LogOut, Monitor, Moon, Pause, PlugZap, Power, SquareTerminal, TriangleAlert, Unplug, WifiOff } from "lucide-react";
import { useEffect, useRef } from "react";
import type { ConsoleCall, ConsoleKind, Ending, Stage } from "../../consoles/call.ts";
import type { Deed, Notice, Step } from "../../consoles/ConsoleScreen.tsx";
import { screenKeyboard } from "../../consoles/screen.ts";
import type { Silence } from "../../consoles/silence.ts";
import { ScreenTools, TerminalTools } from "../../consoles/tools.tsx";
import { Segments } from "../../design/buttons.tsx";
import type { Cluster, Machine } from "../../proxmox/cluster.ts";
import type { Known, Session } from "../../servers/session.ts";
import { Store, useStore } from "../../store.ts";
import { withDe } from "../../words/french.ts";
import { machineIcon, standing as stateOf } from "../../words/machines.ts";
import { commandWords, courseOf, type Situation } from "../commands.ts";
import { type Reading, valueOf } from "../file.ts";
import { titleOf } from "../jobs.ts";
import type { Gap, Way } from "./offer.ts";
import { type Standing, standingOf, turnsOn } from "./standing.ts";

export const kindTitles: Record<ConsoleKind, string> = { screen: "Écran", terminal: "Terminal" };

/** What leads away from the console, or gives the machine what it lacks. Nothing for what cannot be done from here. */
export type Errands = { readAgain?: () => void; give?: { serialPort: Deed; screen: Deed }; showCard?: (slot: string) => void; showAccess?: () => void };
/** The console of a machine as it is now, and what can be done about it, whether it shows on a page or in a window. @property remark what the program in the terminal calls itself */
export type Desk = { ways: Way[]; way: Way | undefined; call: ConsoleCall | undefined; standing: Standing; notice: Notice | undefined; isLive: boolean; choose: (kind: ConsoleKind) => void };

const none = new Store<undefined>(undefined), untitled = new Store({ title: "" }), quiet = new Store<Silence>("none");

/** @param ways nothing until what the machine runs with has been read */
export function useConsole(session: Session, known: Known, cluster: Cluster, machine: Machine, ways: Reading<Way[]>, errands: Errands): Desk {
  const store = session.consoles.of(machine.id), { choice, calls } = useStore(store), offered = valueOf(ways) ?? [], way = offered.find(({ kind }) => kind === choice) ?? offered[0], call = way && calls[way.kind], stage = useStore<Stage | undefined>(call?.stage ?? none);
  const running = known.jobs[machine.id], job = running && !running.failure ? running.job : undefined, situation: Situation = { machine, job, hasOtherNode: false }, standing = standingOf(situation, way ? { value: way } : (ways as Reading<never>), stage), isLive = standing.is === "live";
  const silence = useStore(call?.face.is === "terminal" ? call.face.silence.depth : quiet), dial = () => way && session.consoles.dial(machine, way.kind), isMissing = standing.is === "connecting" && !call, before = useRef(job);
  useEffect(() => {
    // Whoever goes by does not stay that long.
    const timer = isMissing ? setTimeout(dial, 200) : undefined;
    return () => clearTimeout(timer);
  }, [isMissing, way?.kind, machine.id]);
  useEffect(() => {
    // The list of machines takes a few seconds to say so, and what a machine shows first does not wait.
    if (before.current && turnsOn(before.current) && !running && way && !way.gap) dial();
    before.current = job;
  }, [job]);
  useEffect(() => {
    // It may be the machine that went off.
    if (stage && typeof stage === "object") void session.refresh();
  }, [stage]);
  const launch = (command: "start" | "resume" | "reboot") => { const course = courseOf(command, machine); if ("job" in course) void session.launch(course.job, machine); };
  const notice = (isLive && call?.face.is === "terminal" ? silenceNotice(silence, machine, () => (call.face.is === "terminal" ? call.face.press("\r") : undefined), dial) : undefined) ?? noticeFor(standing, machine, job ? `${titleOf(job)}…` : stateOf(machine, cluster).text, { ...errands, dial, launch });
  return { ways: offered, way, call, standing, notice, isLive, choose: kind => store.set({ ...store.get(), choice: kind }) };
}

type Acts = Errands & { dial: () => void; launch: (command: "start" | "resume" | "reboot") => void };
/** Nothing when the console speaks for itself. @param status what the machine is doing, in the words of its header */
function noticeFor(standing: Standing, machine: Machine, status: string, acts: Acts): Notice | undefined {
  const { name } = machine, step = (title: string, deed: Deed | undefined): Step[] => (deed ? [{ title, deed }] : []);
  switch (standing.is) {
    case "live": case "reading": return undefined;
    case "connecting": return { icon: Cable, title: "Connexion…", isWorking: true };
    case "busy": return { icon: machineIcon(machine), title: status, isWorking: true };
    case "template": return { icon: Layers, title: "Un modèle n’a pas de console" };
    case "unknown": return { icon: WifiOff, title: `Pas de nouvelles du serveur ${withDe(name)}` };
    case "unreadable": return { icon: TriangleAlert, title: "Sa configuration ne se lit pas", detail: standing.reason, steps: step("Réessayer", acts.readAgain) };
    case "resting": {
      const { title, icon } = commandWords[standing.command], steps = [{ title, icon, deed: () => acts.launch(standing.command as "start") }];
      return machine.state.is === "paused" ? { icon: Pause, title: `${name} est en pause`, steps } : standing.command === "resume" ? { icon: Moon, title: `${name} est en veille`, steps } : { icon: Power, title: `${name} est éteinte`, steps };
    }
    case "ended": return standing.ending.is === "forbidden" ? { icon: Lock, title: "Il manque un droit à votre compte", detail: rightIn(standing.ending.reason), steps: [...step("Réessayer", acts.dial), ...step("Voir les accès", acts.showAccess)] } : endingNotice(standing.ending, acts.dial);
    case "closed": return gapNotice(standing.kind, standing.gap, machine, acts);
  }
}
/** Of any console that is over. @param hungUp what it means that it has come to its end */
export function endingNotice(ending: Ending, dial: () => void, hungUp: Notice = { icon: LogOut, title: "Session terminée", steps: [{ title: "Se reconnecter", deed: dial }] }): Notice {
  if (ending.is === "hungUp") return hungUp;
  return ending.is === "broken" ? { icon: Unplug, title: "Connexion perdue", detail: ending.reason, steps: [{ title: "Se reconnecter", deed: dial }] } : { icon: TriangleAlert, title: "La console ne s’ouvre pas", detail: ending.reason, steps: [{ title: "Réessayer", deed: dial }] };
}
/** `VM.Console sur /vms/110`, out of `Permission check failed (/vms/110, VM.Console)`. */
const rightIn = (message: string) => { const [, path, right] = message.match(/\((\/\S*), ([A-Za-z.|]+)\)/) ?? []; return right ? `${right} sur ${path}` : message; };

function gapNotice(kind: ConsoleKind, gap: Gap, { name, state }: Machine, { give, showCard, launch }: Acts): Notice {
  // One that is off starts with it.
  const isOn = "load" in state, icon = kind === "screen" ? Monitor : PlugZap, part = kind === "screen" ? "L’écran" : "Le port série";
  if (gap.is === "onceApplied") return { icon, title: `${part} sera là une fois la modification appliquée` };
  if (gap.is === "atNextStart") return { icon, title: `${part} sera là au prochain démarrage`, steps: [{ title: "Redémarrer", deed: { text: `Redémarrer ${name}\u00A0?`, answers: [{ title: "Redémarrer", perform: () => launch("reboot") }] } }] };
  const { lack } = gap, screen = give ? [{ title: "Lui ajouter un écran", deed: give.screen }] : [];
  switch (lack.is) {
    case "serialPort": return { icon, title: "Pour un terminal, il faut un port série", steps: give ? [{ title: "Ajouter un port série", deed: give.serialPort }] : [] };
    // Said as a setting: the usual machine has one, and nothing is broken here.
    case "displayOffSerialPort": return { icon, title: `${name} est réglée sans écran`, detail: `Tout s’affiche dans son terminal, qui reste.${isOn ? "\nUn redémarrage suffit pour lui ajouter un écran." : ""}`, steps: screen };
    case "display": return { icon, title: `${name} n’a pas d’écran`, detail: isOn ? "Un redémarrage suffit pour lui en ajouter un." : undefined, steps: screen };
    case "displayOffCard": return { icon, title: `L’image ${withDe(name)} sort de sa carte graphique`, steps: showCard ? [{ title: "Voir la carte", deed: () => showCard(lack.slot) }] : [] };
  }
}

/** Of a terminal that is open, and shows nothing. */
function silenceNotice(silence: Silence, { name, kind }: Machine, pressReturn: () => void, dial: () => void): Notice | undefined {
  if (silence === "none") return undefined;
  if (silence === "waitingForReturn") return { icon: SquareTerminal, title: `Connecté à ${name}`, steps: [{ title: "Appuyer sur Entrée", icon: CornerDownLeft, deed: pressReturn }] };
  const steps = [{ title: "Se reconnecter", deed: dial }];
  if (kind === "container") return { icon: SquareTerminal, title: `${name} ne répond pas`, steps };
  // Whoever comes second finds the port mute, and a system may well have nothing to say on it.
  return { icon: PlugZap, title: "Rien ne répond sur le port série", detail: "Il n’accepte qu’une console à la fois\u00A0: fermez celle du navigateur si elle est ouverte. Sinon, donnez-lui une session dans Linux\u00A0:", command: "sudo systemctl enable --now serial-getty@ttyS0", steps };
}

/** Which console is on show, among those of the machine, and what the program in it calls itself. */
export function ConsoleChoice({ desk: { ways, way, call, isLive, choose } }: { desk: Desk }) {
  const { title } = useStore<{ title: string }>(call?.face.is === "terminal" ? call.face.state : untitled);
  return (
    <>
      {ways.length > 1 && way ? <Segments label="Console" choices={ways.map(({ kind }) => ({ value: kind, title: kindTitles[kind] }))} value={way.kind} choose={choose} /> : way && <b>{kindTitles[way.kind]}</b>}
      {isLive && title && <small>{title}</small>}
    </>
  );
}

/** What can be done with a console. */
export const ConsoleTools = ({ call: { face }, server, machine }: { call: ConsoleCall; server: string; machine: number }) => (face.is === "terminal" ? <TerminalTools face={face} /> : <KeyboardOf key={`${server} ${machine}`} face={face} server={server} machine={machine} />);
function KeyboardOf({ face, server, machine }: { face: Extract<ConsoleCall["face"], { is: "screen" }>; server: string; machine: number }) {
  const keyboard = useRef<ReturnType<typeof screenKeyboard>>(undefined);
  return <ScreenTools face={face} keyboard={(keyboard.current ??= screenKeyboard(server, machine))} />;
}
