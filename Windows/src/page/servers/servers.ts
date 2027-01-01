import { createContext, useContext } from "react";
import type { Server } from "../../bridge.ts";
import type { Session } from "./session.ts";

/** The servers of this computer, and what can be done to the list. */
export type Servers = {
  list: Server[];
  sessionOf: (server: Server) => Session;
  show: (server: Server) => void;
  /** @param again one that no longer lets this computer in, nothing for one that is not in the list */
  connect: (again?: Server) => void;
  rename: (server: Server, name: string) => Promise<void>;
  forget: (server: Server) => Promise<void>;
};
export const ServersContext = createContext<Servers | undefined>(undefined);
export function useServers(): Servers {
  const found = useContext(ServersContext);
  if (!found) throw new Error("no list of servers");
  return found;
}
