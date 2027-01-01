import type { Fields } from "./fields.ts";

/** What an option made of several values is about, and what Proxmox demands of it. */
export type Layout = {
  /** The names of its main value, the usual one first: `cputype` in `cpu`. */
  main: string[];
  /**
   * - `none`: it does without its main value.
   * - `usual`: Proxmox refuses the others without it, and it says nothing when it is alone: `agent: 0`.
   * - `essential`: nothing is left without it: a disk without a volume. Some options may leave it out, and mean this.
   * - `permanent`: Proxmox refuses to forget the option, so even the usual value is written down.
   */
  need: { is: "none" } | { is: "usual"; value: string } | { is: "essential"; meaning?: string } | { is: "permanent" };
  /** Written without its name, `host` rather than `cputype=host`. Both are read. */
  isBare: boolean;
};

const layout = (main: string[] = [], need: Layout["need"] = { is: "none" }, isBare = true): Layout => ({ main, need, isBare });
const essential = { is: "essential" } as const;
const drive = layout(["file", "volume"], essential);

/** By family: `scsi` for `scsi0`. The model of a card is written in its own way: see `cards.ts`. */
const known: Record<string, Layout> = {
  agent: layout(["enabled"], { is: "usual", value: "0" }), cpu: layout(["cputype"], { is: "usual", value: "kvm64" }),
  machine: layout(["type"]), memory: layout(["current"], { is: "permanent" }), startup: layout(["order"]), vga: layout(["type"]),
  "amd-sev": layout(["type"], essential), "intel-tdx": layout(["type"], essential),
  cicustom: layout(), features: layout(), smbios: layout(), spice_enhancements: layout(), net: layout(), ipconfig: layout(),
  usb: layout(["host"]), hostpci: layout(["host"]), dev: layout(["path"]), virtiofs: layout(["dirid"], essential), rng: layout(["source"], essential),
  watchdog: layout(["model"], { is: "essential", meaning: "i6300esb" }), audio: layout(["device"], essential, false),
  virtio: drive, scsi: drive, sata: drive, ide: drive, efidisk: drive, tpmstate: drive,
  rootfs: layout(["volume"], essential), mp: layout(["volume"], essential), unused: drive,
};

/** `net0` is one of the `net`. */
export const familyOf = (option: string): string => option.replace(/\d.*$/, "");

/** Nothing for an option that is one text. */
export const layoutOf = (option: string): Layout | undefined => known[familyOf(option)];

const written = ({ main }: Layout, fields: Fields): string | undefined => main.map(name => fields.get(name)).find(value => value !== undefined) ?? fields.get();

export function mainOf(layout: Layout, fields: Fields): string | undefined {
  const value = written(layout, fields);
  return layout.need.is === "essential" && !fields.isEmpty ? (value ?? layout.need.meaning) : value;
}

/** @param found the option as it was found, whose spelling is kept. Nothing comes back when nothing is left of the option. */
export function withMain(layout: Layout, fields: Fields, value: string | undefined, found: Fields): Fields | undefined {
  if (layout.need.is === "essential" && value === undefined) return undefined;
  const wanted = value ?? (layout.need.is === "usual" ? layout.need.value : undefined);
  const name = layout.main.find(name => fields.get(name) !== undefined) ?? layout.main.find(name => found.get(name) !== undefined) ?? (layout.isBare ? undefined : layout.main[0]);
  return fields.with(name, wanted);
}

/** Adds the main value Proxmox demands with the others, and takes it away when it says nothing alone. */
export function settled(layout: Layout, fields: Fields): Fields | undefined {
  if (fields.isEmpty) return fields;
  const value = written(layout, fields), { need } = layout;
  if (need.is === "usual") {
    if (value === undefined) return fields.with(undefined, need.value);
    if (value === need.value && fields.names.every(name => layout.main.includes(name))) return undefined;
  }
  return need.is === "essential" && need.meaning !== undefined && value === undefined ? fields.with(undefined, need.meaning) : fields;
}
