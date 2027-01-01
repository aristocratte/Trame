import { type Definition, readingDefinitions } from "../proxmox/storages.ts";
import { attempt } from "../servers/link.ts";
import { explain } from "../servers/refusal.ts";
import type { Session } from "../servers/session.ts";
import { Store } from "../store.ts";

/** The window that sets up a new storage, wherever it has been asked from. @property sleeping those that are switched off: nothing else shows them */
export const adding = new Store<{ session: Session; sleeping: Definition[] } | { failure: string } | undefined>(undefined);

/** As they are now: one that is suspended only shows there. */
export async function addStorage(session: Session): Promise<void> {
  const answer = await attempt(() => readingDefinitions(session.link));
  adding.set("value" in answer ? { session, sleeping: answer.value.filter(({ isOn }) => !isOn) } : { failure: explain(answer.refusal) });
}
