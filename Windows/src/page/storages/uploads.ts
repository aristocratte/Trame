import type { Storage } from "../proxmox/cluster.ts";
import { sendFile, sentName } from "../proxmox/storages.ts";
import { attempt } from "../servers/link.ts";
import { explain } from "../servers/refusal.ts";
import type { Session } from "../servers/session.ts";
import { Store } from "../store.ts";

/** A file of this computer on its way to a storage. @property share what has gone, from 0 to 1 @property failure why it did not get there */
export type Upload = { id: number; name: string; storage: string; size: number; share: number; failure: string | undefined };

/** The files on their way to the storages of a server. They go on whatever page is on show. */
export class Uploads {
  readonly all = new Store<Upload[]>([]);
  readonly #session: Session;
  readonly #stops = new Map<number, AbortController>();
  #rank = 0;

  constructor(session: Session) {
    this.#session = session;
  }

  async send(file: File, storage: Storage): Promise<void> {
    const id = ++this.#rank, stop = new AbortController(), { link } = this.#session;
    this.#stops.set(id, stop);
    this.all.set([...this.all.get(), { id, name: sentName(file.name), storage: storage.id, size: file.size, share: 0, failure: undefined }]);
    const answer = await attempt(async () => this.#session.run(() => sendFile(link, file, storage, share => this.#learn(id, { share }), stop.signal)));
    const failure = "refusal" in answer ? explain(answer.refusal) : answer.value;
    if (failure && !stop.signal.aborted) this.#learn(id, { failure });
    else this.#forget(id);
  }

  stop(id: number): void {
    this.#stops.get(id)?.abort();
    this.#forget(id);
  }

  #learn(id: number, news: Partial<Upload>): void {
    this.all.set(this.all.get().map(upload => (upload.id === id ? { ...upload, ...news } : upload)));
  }
  #forget(id: number): void {
    this.#stops.delete(id);
    this.all.set(this.all.get().filter(upload => upload.id !== id));
  }
}
