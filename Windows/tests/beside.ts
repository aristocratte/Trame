/** An answer with what Proxmox puts beside it. */
export class Beside {
  readonly data: unknown;
  readonly beside: Record<string, unknown>;
  constructor(data: unknown, beside: Record<string, unknown>) {
    this.data = data;
    this.beside = beside;
  }
}
/** What a program prints, passed on as it comes, without a word on whether it went well. */
export class Bare {
  readonly data: unknown;
  constructor(data: unknown) {
    this.data = data;
  }
}
type Options = Record<string, string>;
export const given = (asked: URLSearchParams): Options => Object.fromEntries([...asked].filter(([name]) => !["digest", "delete"].includes(name)));
/** What becomes of options once some are changed and others taken away. */
export const merged = (old: Options, asked: URLSearchParams): Options => {
  const own = { ...old, ...given(asked) };
  for (const name of asked.get("delete")?.split(",") ?? []) delete own[name];
  return own;
};
