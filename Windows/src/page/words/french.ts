/** `d’essai`, `de nas` */
export const withDe = (name: string): string => (/^[aeiouyàâéèêëîïôöùûü]/i.test(name) && !/^y/i.test(name) ? `d’${name}` : `de ${name}`);

/** `1 machine`, `3 machines` */
export const counted = (count: number, word: string, several = `${word}s`): string => `${count} ${count > 1 ? several : word}`;

/** `Avant mise à jour` becomes `Avant-mise-a-jour`: people think in words, Proxmox takes neither spaces nor accents. */
export const spelled = (text: string): string =>
  text.replaceAll("œ", "oe").replaceAll("æ", "ae").normalize("NFD").replace(/\p{M}/gu, "").replace(/[\s\p{P}]/gu, character => (/[_-]/.test(character) ? character : "-")).replace(/[^a-z0-9_-]/gi, "");
