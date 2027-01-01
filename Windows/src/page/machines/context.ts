import { createContext, useContext } from "react";
import { type Cluster, loadOf, type Machine } from "../proxmox/cluster.ts";
import type { Known, Session } from "../servers/session.ts";
import type { Subject } from "../shell/place.ts";
import { useStore } from "../store.ts";
import type { FileState, MachineFile } from "./file.ts";

/** What every page of a machine works with. */
export type OnMachine = {
  session: Session;
  known: Known;
  cluster: Cluster;
  machine: Machine;
  file: MachineFile;
  state: FileState;
  open: (subject: Subject) => void;
};

export const MachineContext = createContext<OnMachine | undefined>(undefined);

/** The machine on show. */
export function useMachine(): OnMachine {
  const found = useContext(MachineContext);
  if (!found) throw new Error("no machine on show");
  return found;
}

/** One machine of a session, with what is being changed in it. */
export function useMachineOf(session: Session, cluster: Cluster, machine: Machine, open: OnMachine["open"]): OnMachine {
  const file = session.file(machine.id), state = useStore(file.state), known = useStore(session.known);
  return { session, known, cluster, machine, file, state, open };
}

export const isOn = (machine: Machine): boolean => loadOf(machine) !== undefined;
