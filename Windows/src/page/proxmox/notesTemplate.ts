/** Proxmox takes the notes of a backup on a single line, where `\n` starts another, and replaces the variables in them: `{{vmid}}`. */
export const writeNotes = (notes: string): string => notes.replaceAll("\\", "\\\\").split(/\r?\n/).join("\\n");
export const readNotes = (template: string): string => template.replace(/\\(.)/g, (_, letter: string) => (letter === "n" ? "\n" : letter));
/** For notes typed by hand, where nothing is to be replaced. Nothing escapes braces: an invisible character between the first two keeps them from being read. */
export const writePlainNotes = (notes: string): string => writeNotes(notes).replace(/\{\{(?=[^\s{}]+\}\})/g, "{\u2060{");
