import { createContext, useContext, useEffect, useState } from "react";
import { type Reading, reading, valueOf } from "../machines/file.ts";
import type { Cluster } from "../proxmox/cluster.ts";
import { attempt } from "../servers/link.ts";
import { explain } from "../servers/refusal.ts";
import type { Known, Session } from "../servers/session.ts";
import type { Subject } from "../shell/place.ts";

/** What a page about the server works on. @property node the host itself, for what belongs to one. The rest belongs to all of them: accounts, scheduled backups… */
export type OnHost = { session: Session; known: Known; cluster: Cluster; node: string; open: (subject: Subject) => void };
export const HostContext = createContext<OnHost | undefined>(undefined);
export function useHost(): OnHost {
  const found = useContext(HostContext);
  if (!found) throw new Error("no host on show");
  return found;
}

/**
 * What a page reads of the server and changes there. Read again after each change, and when the window comes back in front: somebody may have changed it from the browser.
 * @param read asked again when one of the `causes` changes
 */
export function useDesk<Value>(read: () => Promise<Value>, causes: unknown[]) {
  const { session } = useHost(), [answer, setAnswer] = useState<Reading<Value>>(), [refusal, setRefusal] = useState<string>(), [work, setWork] = useState<string>();
  const load = async () => {
    const next = await reading(read);
    // What was read stays on show while the server does not answer.
    setAnswer(before => (next && "failure" in next && valueOf(before) !== undefined ? before : next));
  };
  useEffect(() => {
    void load();
    const look = () => void load();
    window.addEventListener("focus", look);
    return () => window.removeEventListener("focus", look);
  }, causes);
  /** @returns whether it went through */
  const told = async (ask: () => Promise<unknown>): Promise<boolean> => {
    const answer = await attempt(ask);
    setRefusal("refusal" in answer ? explain(answer.refusal) : undefined);
    await load();
    return "value" in answer;
  };
  /** Starts something that takes a while, and follows it to its end. @param title `Création de tank` */
  const follow = async (title: string, begin: () => Promise<string | undefined>): Promise<boolean> => {
    setWork(title);
    setRefusal(undefined);
    const failure = await session.run(begin);
    setRefusal(failure && `${title}\u00A0: ${failure}`);
    setWork(undefined);
    await load();
    return failure === undefined;
  };
  return { answer, value: valueOf(answer), failure: answer && "failure" in answer ? answer.failure : undefined, load, refusal, setRefusal, work, ask: told, follow };
}
export type Desk<Value> = ReturnType<typeof useDesk<Value>>;
