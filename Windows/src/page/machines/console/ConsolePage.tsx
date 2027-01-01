import { AppWindow, ClockArrowUp, KeyRound } from "lucide-react";
import { useEffect, useState } from "react";
import type { Place } from "../../../bridge.ts";
import { ConsoleFrame, ConsoleScreen, type Deed, DeedButton } from "../../consoles/ConsoleScreen.tsx";
import styles from "../../consoles/consoles.module.css";
import { Tool } from "../../consoles/tools.tsx";
import { loadOf } from "../../proxmox/cluster.ts";
import type { Setting } from "../../proxmox/configuration/configuration.ts";
import { container, device, virtual } from "../../proxmox/configuration/settings.ts";
import { useMachine } from "../context.ts";
import { configurationOf, failureOf, type Reading, valueOf } from "../file.ts";
import { RefusalNotice } from "../marks.tsx";
import { ConsoleChoice, ConsoleTools, useConsole } from "./ConsoleDesk.tsx";
import { type Inventory, loginOf, type Way, waysInto } from "./offer.ts";

/** Whether the console of a machine has gone to a window of its own. */
function useIsElsewhere({ server, machine }: Place): boolean {
  const [open, setOpen] = useState<Place[]>([]);
  useEffect(() => window.trame.watchConsoleWindows(setOpen), []);
  return open.some(other => other.server === server && other.machine === machine);
}

/** The machine itself: its text console, and its screen when it has one. */
export function ConsolePage() {
  const { session, known, cluster, machine, file, state, open } = useMachine(), place = { server: session.server.id, machine: machine.id }, isElsewhere = useIsElsewhere(place), setup = valueOf(state.setup), failure = failureOf(state.setup), [refusal, setRefusal] = useState<string>();
  const inventory: Inventory | undefined = setup && { running: setup.current, stored: setup.next, wanted: configurationOf(state) };
  // A container has the same one whatever is set: nobody waits for its settings to be read.
  const ways: Reading<Way[]> = machine.kind === "container" ? { value: [{ kind: "terminal", gap: undefined }] } : inventory ? { value: waysInto(machine.kind, inventory) } : failure ? { failure } : undefined;
  const storages = () => session.storagesFor(machine.node, "backup");

  /** Something the machine only takes at its next start. One that is off has it when it starts: there is nothing to ask. */
  const giving = (setting: Setting<string>, value: string, text: string, consequence: string): Deed => {
    const give = async (restartsNow: boolean) => {
      const isDone = await file.setNow(session.link, machine, storages(), setting, value), { refusal } = file.state.get();
      setRefusal(isDone ? undefined : refusal);
      if (isDone && restartsNow) await session.launch({ is: "power", action: "reboot" }, machine);
    };
    return loadOf(machine) ? { text, consequence, answers: [{ title: "Au prochain démarrage", perform: () => void give(false) }, { title: "Redémarrer maintenant", perform: () => void give(true) }] } : () => void give(false);
  };
  const desk = useConsole(session, known, cluster, machine, isElsewhere ? undefined : ways, {
    readAgain: () => void file.load(session.link, machine, storages()),
    give: {
      serialPort: giving(device.serialPort(configurationOf(state).freeSlot("serial", 4) ?? "serial0"), "socket", `Ajouter un port série à ${machine.name}\u00A0?`, "Elle doit redémarrer pour l’avoir."),
      screen: giving(virtual.display, "std", `Ajouter un écran à ${machine.name}\u00A0?`, "Son réglage Affichage, dans Matériel, devient VGA standard. Elle doit redémarrer pour l’avoir."),
    },
    showCard: slot => open({ is: "machine", id: machine.id, tab: "hardware", setting: device.pci(slot).id }),
    showAccess: () => open({ is: "machine", id: machine.id, tab: "access" }),
  });
  const showWindow = () => {
    // A serial port only takes one console at a time: this one makes room for the other.
    session.consoles.hangUp(machine.id);
    void window.trame.showConsoleWindow(place);
  };
  if (isElsewhere) return <ConsoleFrame><ConsoleScreen call={undefined} isLive={false} notice={{ icon: AppWindow, title: "La console est dans sa fenêtre", steps: [{ title: "La ramener ici", deed: () => void window.trame.closeConsoleWindow(place) }, { title: "Afficher la fenêtre", deed: showWindow }] }} /></ConsoleFrame>;

  // A virtual machine asks by itself, and Proxmox has nothing to say about it.
  const login = machine.kind === "container" && inventory && desk.isLive ? loginOf(inventory) : undefined, { call, standing, isLive } = desk, isOutOfReach = standing.is === "template" || standing.is === "unknown" || !desk.way;
  return (
    <>
      {refusal && <RefusalNotice dismiss={() => setRefusal(undefined)}>{refusal}</RefusalNotice>}
      <ConsoleFrame strip={!isOutOfReach && (
        <>
          <ConsoleChoice desk={desk} />
          <div className={styles.tools}>
            {login === "asked" && <DeedButton disabled={state.isApplying} step={{ title: "Entrer sans identifiants", icon: KeyRound, deed: giving(container.consoleMode, "shell", `Entrer dans ${machine.name} sans identifiants\u00A0?`, "La console s’ouvrira directement en root. Tous ceux qui ont le droit de l’ouvrir auront donc tous les pouvoirs dans ce conteneur. Il doit redémarrer pour que ça change.") }} />}
            {login === "askedUntilNextStart" && <span className={styles.later}><ClockArrowUp size={13} strokeWidth={2} color="var(--warning)" aria-hidden />Sans identifiants au prochain démarrage</span>}
            {isLive && call && <><ConsoleTools call={call} server={place.server} machine={machine.id} /><Tool icon={AppWindow} title="Ouvrir dans une fenêtre" isNamed={false} onClick={showWindow} /></>}
          </div>
        </>
      )}>
        <ConsoleScreen call={call} notice={desk.notice} isLive={isLive} />
      </ConsoleFrame>
    </>
  );
}
