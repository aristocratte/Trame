/** Words as they are typed rather than as they are written: `Cœurs` is `coeurs`, `d’ensemble` is `d` and `ensemble`. */
const wordsOf = (text: string): string[] => text.toLowerCase().replaceAll("œ", "oe").normalize("NFD").replace(/\p{M}/gu, "").match(/[\p{L}\p{N}]+/gu) ?? [];
const little = new Set(["a", "au", "aux", "cette", "d", "de", "des", "du", "en", "et", "l", "la", "le", "les", "ma", "machine", "mon", "sur", "un", "une"]);
/** « Supprimer la machine » asks for one thing. Unless there is nothing but little words. */
const tellingWords = (text: string) => { const words = wordsOf(text), telling = words.filter(word => !little.has(word)); return telling.length ? telling : words; };

/** What something can be found by. @property otherNames what else people call it: « ram » for the memory @property name what Proxmox calls it: `onboot` for « Démarrer avec le serveur » @property owner what it belongs to: « éteindre home-lab » is « éteindre », and « home-lab » alone is not */
export type SearchText = { title: string; otherNames?: readonly string[]; name?: string; keywords?: string; owner?: string };

/** The closest first. « ram » is the memory before it is « RAM chiffrée ». */
const closenesses = ["wholeTitle", "wholeOtherName", "startOfTitle", "startOfWord", "startOfOtherName", "name", "keyword"] as const;
export type Closeness = (typeof closenesses)[number];
const rank = (closeness: Closeness) => closenesses.indexOf(closeness);
/** @property missing words typed that it knows nothing of. « Ajouter de la ram » is about the memory all the same. */
export type Match = { missing: number; closeness: Closeness };
const compare = (a: Match, b: Match) => a.missing - b.missing || rank(a.closeness) - rank(b.closeness);

/** Nothing when what is typed has nothing to do with it. */
export function matchOf(typed: string, { title, otherNames = [], name = "", keywords = "", owner = "" }: SearchText): Match | undefined {
  const whole = tellingWords(title).join(" "), others = otherNames.map(other => tellingWords(other).join(" ")), titleWords = wordsOf(title), names = wordsOf(name), rest = [...wordsOf(keywords), ...otherNames.flatMap(wordsOf)], owners = wordsOf(owner);
  /** Of the words together, in their order. */
  const ofAll = (words: string[]): Closeness | undefined => {
    const text = words.join(" ");
    return !text ? undefined : whole === text ? "wholeTitle" : others.includes(text) ? "wholeOtherName" : whole.startsWith(text) ? "startOfTitle" : others.some(other => other.startsWith(text)) ? "startOfOtherName" : undefined;
  };
  const ofOne = (word: string): Closeness | undefined => {
    // One or two letters are in the middle of everything.
    const isShort = word.length < 3;
    if (titleWords.some(own => own.startsWith(word))) return "startOfWord";
    if (names.some(own => (isShort ? own.startsWith(word) : own.includes(word)))) return "name";
    return rest.some(own => (isShort ? own === word : own.startsWith(word))) ? "keyword" : undefined;
  };
  const matchOfWords = (words: string[]): Match | undefined => {
    const together = ofAll(words);
    if (together) return { missing: 0, closeness: together };
    // Each word may be found in its own place. The least telling one decides.
    const found = words.flatMap(word => { const closeness = ofOne(word); return closeness ? [{ word, closeness }] : []; }), weakest = found.map(({ closeness }) => closeness).sort((a, b) => rank(b) - rank(a))[0];
    if (!weakest) return undefined;
    const match = { missing: words.length - found.length, closeness: ofAll(found.map(({ word }) => word)) ?? weakest };
    // Half of a sentence has to name the thing: anything less is a coincidence.
    return match.missing && rank(match.closeness) > rank("startOfWord") ? undefined : match;
  };
  const words = tellingWords(typed), withoutOwner = words.filter(word => !owners.some(own => own.startsWith(word)));
  return [words, withoutOwner].flatMap(words => matchOfWords(words) ?? []).sort(compare)[0];
}

/** The best match first. What matches equally well stays in order. */
export function matching<Item>(items: readonly Item[], typed: string, textOf: (item: Item) => SearchText): { item: Item; match: Match }[] {
  const found = items.flatMap(item => { const match = matchOf(typed, textOf(item)); return match ? [{ item, match }] : []; }).sort((a, b) => compare(a.match, b.match)), best = found[0]?.match;
  // Next to a whole match, half ones are noise. Without any, only the closest are worth showing.
  return best ? found.filter(({ match }) => (best.missing === 0 ? match.missing === 0 : compare(match, best) === 0)) : [];
}
export const ranked = <Item,>(items: readonly Item[], typed: string, textOf: (item: Item) => SearchText): Item[] => matching(items, typed, textOf).map(({ item }) => item);
