/** What draws the screen of a virtual machine. `qxl` is SPICE, which can have several screens. @property memory what Proxmox gives it when nobody says how much, in MiB: nothing when it draws nothing */
export const displays = {
  std: { title: "VGA standard", help: "Marche avec tous les systèmes, sans pilote.", memory: 16 },
  virtio: { title: "VirtIO-GPU", help: "Rapide et en haute définition, avec les pilotes VirtIO.", memory: 256 },
  "virtio-gl": { title: "VirGL", help: "Comme VirtIO-GPU, avec la 3D calculée par la carte graphique de l’hôte.", memory: 256 },
  qxl: { title: "SPICE", help: "Plusieurs écrans, le son et le copier-coller, avec un client SPICE.", memory: 16 },
  serial: { title: "Terminal série", help: "Du texte seulement, sur un port série.", memory: undefined },
  none: { title: "Aucun", help: "Sans image, par exemple quand la machine a sa propre carte graphique.", memory: undefined },
  vmware: { title: "VMware", help: "Pour un système venu de VMware.", memory: 16 },
  cirrus: { title: "Cirrus", help: "Pour un système très ancien, faute de mieux.", memory: 4 },
} as const;
export type DisplayKind = keyof typeof displays;

/** `std`, `qxl2`, `serial0`. Nothing for one that a later version of Proxmox adds. */
export function kindOf(display: string): DisplayKind | undefined {
  if (/^qxl[2-4]?$/.test(display)) return "qxl";
  if (/^serial[0-3]$/.test(display)) return "serial";
  return display in displays && display !== "serial" ? (display as DisplayKind) : undefined;
}
/** The only display that speaks SPICE. */
export const hasSpice = (display: string): boolean => kindOf(display) === "qxl";
export const screensOf = (display: string): number => Number(display.match(/^qxl([2-4])$/)?.[1] ?? 1);
/** Whether there is something to look at: text only is for a terminal. */
export const hasPicture = (display: string): boolean => !["serial", "none"].includes(kindOf(display) ?? "");
