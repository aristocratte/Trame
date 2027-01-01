import { useSyncExternalStore } from "react";

/** A value several parts of the page look at. */
export class Store<Value> {
  #value: Value;
  readonly #watchers = new Set<() => void>();

  constructor(value: Value) {
    this.#value = value;
  }

  readonly get = (): Value => this.#value;

  readonly set = (value: Value): void => {
    if (Object.is(value, this.#value)) return;
    this.#value = value;
    for (const watcher of this.#watchers) watcher();
  };

  readonly watch = (watcher: () => void): (() => void) => {
    this.#watchers.add(watcher);
    return () => void this.#watchers.delete(watcher);
  };
}

export const useStore = <Value>(store: Pick<Store<Value>, "get" | "watch">): Value => useSyncExternalStore(store.watch, store.get);

/** What this computer remembers of how the page was left. */
export function remembered<Value extends string>(key: string, usual: Value): Store<Value> {
  const store = new Store((localStorage.getItem(key) as Value | null) ?? usual);
  store.watch(() => localStorage.setItem(key, store.get()));
  return store;
}
