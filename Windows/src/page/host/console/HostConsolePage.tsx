import { HostTerminal } from "../../consoles/HostTerminal.tsx";
import { useHost } from "../host.ts";
import { HostFrame } from "../HostFrame.tsx";

/** The shell of the server itself, with all the height there is. */
export function HostConsolePage() {
  const { session, node } = useHost();
  return <HostFrame section="console" isFilled><HostTerminal session={session} node={node} program="login" /></HostFrame>;
}
