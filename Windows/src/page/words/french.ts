/** `d’essai`, `de nas` */
export const withDe = (name: string): string => (/^[aeiouyàâéèêëîïôöùûü]/i.test(name) && !/^y/i.test(name) ? `d’${name}` : `de ${name}`);

/** `1 machine`, `3 machines` */
export const counted = (count: number, word: string, several = `${word}s`): string => `${count} ${count > 1 ? several : word}`;
