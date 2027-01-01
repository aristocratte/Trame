import { Cable, Check } from "lucide-react";
import { useEffect } from "react";
import type { HostProgram } from "../../bridge.ts";
import { endingNotice } from "../machines/console/ConsoleDesk.tsx";
import type { Session } from "../servers/session.ts";
import { Store, useStore } from "../store.ts";
import type { Stage } from "./call.ts";
import { ConsoleFrame, ConsoleScreen } from "./ConsoleScreen.tsx";
import styles from "./consoles.module.css";
import { TerminalTools } from "./tools.tsx";

const none = new Store<Stage>("connecting"), untitled = new Store({ title: "" });

/** A terminal of the server itself, in its frame. It stays open when it is not on show. */
export function HostTerminal({ session, node, program }: { session: Session; node: string; program: HostProgram }) {
  const call = useStore(session.consoles.shell(node, program)), stage = useStore(call?.stage ?? none), face = call?.face.is === "terminal" ? call.face : undefined, { title } = useStore<{ title: string }>(face?.state ?? untitled), isLive = stage === "live", dial = () => session.consoles.run(node, program);
  useEffect(() => void (call ?? dial()), [session, node, program]);
  const notice = isLive ? undefined : stage === "connecting" ? { icon: Cable, title: "Connexion…", isWorking: true } : endingNotice(stage, dial, ...(program === "upgrade" ? [{ icon: Check, title: "Terminé" }] : []));
  return (
    <ConsoleFrame strip={isLive && face && <><b>{title || node}</b><div className={styles.tools}><TerminalTools face={face} /></div></>}>
      <ConsoleScreen call={call} notice={notice} isLive={isLive} />
    </ConsoleFrame>
  );
}
