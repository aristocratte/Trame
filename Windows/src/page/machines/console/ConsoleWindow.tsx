import { Maximize, Minimize } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import type { Place, Server } from "../../../bridge.ts";
import { ConsoleScreen } from "../../consoles/ConsoleScreen.tsx";
import styles from "../../consoles/consoles.module.css";
import { takeEveryKey } from "../../consoles/keyboard.ts";
import { Tool } from "../../consoles/tools.tsx";
import { type Cluster, loadOf, type Machine } from "../../proxmox/cluster.ts";
import { type Known, Session } from "../../servers/session.ts";
import { useStore } from "../../store.ts";
import { failureOf, valueOf } from "../file.ts";
import { ConsoleChoice, ConsoleTools, useConsole } from "./ConsoleDesk.tsx";
import { onlyOpen, waysInto } from "./offer.ts";

/** The console a window was opened for, nothing for the usual one. */
export function placeIn(hash: string): Place | undefined {
  const asked = new URLSearchParams(hash.replace(/^#/, "")), server = asked.get("server"), machine = Number(asked.get("machine"));
  return server && machine ? { server, machine } : undefined;
}

/** A console and nothing else, from edge to edge. */
export function ConsoleWindow({ server, machine: id }: { server: Server; machine: number }) {
  const session = useMemo(() => new Session(server), [server]), known = useStore(session.known), machine = known.cluster?.machines.find(machine => machine.id === id);
  useEffect(() => {
    session.isOnShow.set(true);
    return session.follow();
  }, [session]);
  // The machine is gone.
  useEffect(() => void (known.cluster && !machine && window.close()), [known.cluster, machine]);
  return machine && known.cluster ? <Board session={session} known={known} cluster={known.cluster} machine={machine} /> : <div className={styles.window}><header className={styles.bar} /></div>;
}

function Board({ session, known, cluster, machine }: { session: Session; known: Known; cluster: Cluster; machine: Machine }) {
  const file = session.file(machine.id), state = useStore(file.state), setup = valueOf(state.setup), failure = failureOf(state.setup), isFull = useIsFull(), read = () => void file.load(session.link, machine, []);
  useEffect(read, [known.endedJobs[machine.id], !!loadOf(machine)]);
  useEffect(() => void (document.title = machine.name), [machine.name]);
  // What the machine lacks is given to it from its page.
  const ways = machine.kind === "container" ? { value: [{ kind: "terminal" as const, gap: undefined }] } : setup ? { value: onlyOpen(waysInto(machine.kind, { running: setup.current, stored: setup.next, wanted: setup.next })) } : failure ? { failure } : undefined;
  const desk = useConsole(session, known, cluster, machine, ways, { readAgain: read }), { call, notice, isLive } = desk;
  return (
    <div className={styles.window}>
      <header className={styles.bar}>
        <b>{machine.name}</b>
        {desk.way && <ConsoleChoice desk={desk} />}
        <div className={styles.tools}>
          {isLive && call && <ConsoleTools call={call} server={session.server.id} machine={machine.id} />}
          <Tool icon={isFull ? Minimize : Maximize} title={isFull ? "Quitter le plein écran" : "Plein écran"} help="Plein écran (F11)" isNamed={false} onClick={toggleFullScreen} />
        </div>
      </header>
      <ConsoleScreen call={call} notice={notice} isLive={isLive} />
    </div>
  );
}

function toggleFullScreen(): void {
  if (document.fullscreenElement) return void document.exitFullscreen();
  void document.documentElement.requestFullscreen().then(takeEveryKey);
}
/** Whether the window fills the screen. F11 goes there and back, whoever has the keyboard. */
function useIsFull(): boolean {
  const [isFull, setFull] = useState(false);
  useEffect(() => {
    const look = () => setFull(!!document.fullscreenElement), press = (event: KeyboardEvent) => {
      if (event.key !== "F11") return;
      event.preventDefault();
      event.stopImmediatePropagation();
      toggleFullScreen();
    };
    document.addEventListener("fullscreenchange", look);
    window.addEventListener("keydown", press, { capture: true });
    return () => {
      document.removeEventListener("fullscreenchange", look);
      window.removeEventListener("keydown", press, { capture: true });
    };
  }, []);
  return isFull;
}
