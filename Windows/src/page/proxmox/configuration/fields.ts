/**
 * Several values in one option: `local-lvm:vm-109-disk-0,size=32G`.
 * Keeps the order and the values nobody here knows, so that changing one leaves the others as they were.
 */
export class Fields {
  readonly #parts: readonly { name: string | undefined; value: string }[];

  private constructor(parts: readonly { name: string | undefined; value: string }[]) {
    this.#parts = parts;
  }

  static read(text: string | undefined): Fields {
    return new Fields((text ?? "").split(",").filter(part => part.trim()).map(part => {
      const equals = part.indexOf("=");
      return equals < 0 ? { name: undefined, value: part } : { name: part.slice(0, equals), value: part.slice(equals + 1) };
    }));
  }

  /** @param name nothing for the value written without one: Proxmox puts it first. */
  get(name?: string): string | undefined {
    return this.#parts.find(part => part.name === name)?.value;
  }

  get names(): string[] {
    return this.#parts.flatMap(part => part.name ?? []);
  }

  get isEmpty(): boolean {
    return this.#parts.length === 0;
  }

  /** As Proxmox writes it. */
  get text(): string {
    return this.#parts.map(({ name, value }) => (name === undefined ? value : `${name}=${value}`)).join(",");
  }

  with(name: string | undefined, text: string | undefined): Fields {
    // A comma would start another value.
    const value = text?.replace(/[,\n\r]/g, ""), place = this.#parts.findIndex(part => part.name === name);
    if (value === undefined) return place < 0 ? this : new Fields(this.#parts.toSpliced(place, 1));
    if (place >= 0) return new Fields(this.#parts.with(place, { name, value }));
    return new Fields(name === undefined ? [{ name, value }, ...this.#parts] : [...this.#parts, { name, value }]);
  }

  /** Puts a value at the head, without a name when it has none. */
  ledBy(value: string, name?: string): Fields {
    return new Fields([{ name, value }, ...this.#parts.filter(part => part.name !== name)]);
  }

  /** The same values, in whatever order. */
  matches(other: Fields): boolean {
    const words = (fields: Fields) => fields.#parts.map(({ name, value }) => `${name}\n${value}`).sort().join("\0");
    return words(this) === words(other);
  }
}
