/** Why Proxmox would turn down what has been typed. */
export class Flaw extends Error {}
/** Nothing when nothing is wrong. */
export function flawIn(check: () => unknown): string | undefined {
  try {
    check();
    return undefined;
  } catch (error) {
    if (error instanceof Flaw) return error.message;
    throw error;
  }
}

/** Whether something is so, as far as anybody can tell from here. In this order: the least of several says whether they are all so, the greatest whether one of them is. */
export const guess = { no: 0, unsure: 1, yes: 2 } as const;
export type Guess = (typeof guess)[keyof typeof guess];
export const surely = (isSo: boolean): Guess => (isSo ? guess.yes : guess.no);
export const least = (guesses: Guess[]): Guess => guesses.reduce((a, b) => (a < b ? a : b), guess.yes as Guess);
export const most = (guesses: Guess[], none: Guess = guess.no): Guess => (guesses.length ? guesses.reduce((a, b) => (a > b ? a : b)) : none);

const listed = new Intl.ListFormat("fr-FR", { type: "conjunction" });
/** `80, 443 et 8080` */
export const spokenList = (words: string[]): string => listed.format(words);

/** One address, or a network: `192.168.1.42`, `10.0.0.0/8`, `2001:db8::/32`. @property bytes 4 of them, or 16 @property prefix nothing for a single address */
export type Range = { bytes: number[]; prefix: number | undefined };

function bytesOf(text: string): number[] | undefined {
  const parts = text.split(".");
  if (parts.length === 4 && parts.every(part => /^(0|[1-9]\d{0,2})$/.test(part) && Number(part) < 256)) return parts.map(Number);
  if (!text.includes(":") || !/^[\da-f:.]+$/i.test(text)) return undefined;
  const halves = text.split("::"), words = (half: string | undefined): (number | undefined)[] => (half ? half.split(":").flatMap(word => {
    if (word.includes(".")) { const four = bytesOf(word); return four ? [four[0]! * 256 + four[1]!, four[2]! * 256 + four[3]!] : [undefined]; }
    return [/^[\da-f]{1,4}$/i.test(word) ? Number.parseInt(word, 16) : undefined];
  }) : []);
  const first = words(halves[0]), last = words(halves[1]), missing = 8 - first.length - last.length;
  if (halves.length > 2 || (halves.length === 2 ? missing < 1 : missing !== 0)) return undefined;
  const all = [...first, ...Array<number>(halves.length === 2 ? missing : 0).fill(0), ...last];
  return all.includes(undefined) ? undefined : all.flatMap(word => [word! >> 8, word! & 255]);
}
/** What is left of an address when only its first bits count. */
const networkOf = (bytes: number[], prefix: number) => bytes.map((byte, index) => byte & (0xff00 >> Math.min(8, Math.max(0, prefix - index * 8))) & 255);

export function readRange(text: string): Range {
  const [address = "", length, ...rest] = text.split("/"), bytes = bytesOf(address);
  if (!bytes) throw new Flaw(`${text} n’est pas une adresse`);
  if (length === undefined) return { bytes, prefix: undefined };
  if (rest.length || !/^\d+$/.test(length) || Number(length) > bytes.length * 8) throw new Flaw(`Après /, un nombre de 0 à ${bytes.length * 8}`);
  // Proxmox turns down a network written from one of its machines, `192.168.1.155/24`.
  return { bytes: networkOf(bytes, Number(length)), prefix: Number(length) };
}
export const rangeIn = (text: string): Range | undefined => {
  try { return readRange(text); } catch { return undefined; }
};
/** Whether the other one is wholly inside. */
export const contains = (range: Range, other: Range): boolean => {
  const length = range.prefix ?? range.bytes.length * 8;
  return range.bytes.length === other.bytes.length && length <= (other.prefix ?? other.bytes.length * 8) && range.bytes.join() === networkOf(other.bytes, length).join();
};
/** As Proxmox writes it. */
export function writeRange({ bytes, prefix }: Range): string {
  const end = prefix === undefined ? "" : `/${prefix}`;
  if (bytes.length === 4) return bytes.join(".") + end;
  const words = Array.from({ length: 8 }, (_, index) => (bytes[index * 2]! * 256 + bytes[index * 2 + 1]!).toString(16));
  // The longest run of zeros is left out, the first when several are.
  let [start, length] = [0, 1];
  for (let from = 0; from < 8; from += 1) {
    let run = 0;
    while (words[from + run] === "0") run += 1;
    if (run > length) [start, length] = [from, run];
  }
  return (length > 1 ? `${words.slice(0, start).join(":")}::${words.slice(start + length).join(":")}` : words.join(":")) + end;
}
const isAfter = (a: Range, b: Range) => a.bytes.some((byte, index) => byte !== b.bytes[index] && byte > b.bytes[index]! && a.bytes.slice(0, index).join() === b.bytes.slice(0, index).join());
export const isBetween = (first: Range, address: Range, last: Range): boolean => first.bytes.length === address.bytes.length && !isAfter(first, address) && !isAfter(address, last);

/** `bureau`, or `guest/bureau` and `dc/bureau` when Proxmox says whose it is. */
const isName = (text: string) => /^(guest\/|dc\/)?[a-z][\w-]+$/i.test(text);
/** Whether it stands for addresses saved somewhere: `bureau`, `+maison`. */
export const isNamed = (text: string): boolean => isName(text.replace(/^\+/, ""));

/** Where a rule applies, the way Proxmox writes it: `192.168.1.0/24`, `10.0.0.1-10.0.0.9`, `bureau`, `+maison`. @returns what to send */
export function addressInRule(typed: string): string {
  const text = typed.trim();
  if (!text) throw new Flaw("Il manque l’adresse");
  if (isNamed(text)) return text;
  const parts = text.split(",").map(part => part.trim());
  if (parts.includes("")) throw new Flaw("Il manque une adresse avant ou après une virgule");
  if (parts.some(part => part.includes("-"))) {
    if (parts.length > 1) throw new Flaw("Une plage d’adresses s’écrit seule");
    const [start = "", ...end] = text.split("-"), first = readRange(start.trim()), last = readRange(end.join("-").trim());
    if (first.prefix !== undefined || last.prefix !== undefined) throw new Flaw("Une plage va d’une adresse à une autre, sans /");
    if (first.bytes.length !== last.bytes.length) throw new Flaw("IPv4 et IPv6 ne se mélangent pas");
    if (isAfter(first, last)) throw new Flaw("La plage finit avant de commencer");
    return `${writeRange(first)}-${writeRange(last)}`;
  }
  const found = parts.map(readRange);
  if (new Set(found.map(({ bytes }) => bytes.length)).size > 1) throw new Flaw("IPv4 et IPv6 ne se mélangent pas");
  return found.map(writeRange).join(",");
}
/** What a name stands for: one address or one network. */
export const oneAddress = (typed: string): string => writeRange(readRange(typed.trim()));
/** What goes in a set: one address, one network, or the name of one. */
export const addressInSet = (typed: string): string => (isName(typed.trim()) ? typed.trim() : oneAddress(typed));
/** In a sentence: `maison`, `10.0.0.1 à 10.0.0.9`, `10.0.0.1 et 10.0.0.2`. */
export const spokenAddress = (text: string): string => (isNamed(text) ? text.replace(/^\+/, "").split("/").at(-1)! : spokenList(text.replaceAll("-", " à ").split(",")));

/** Whether a protocol has ports at all. */
export const arePortsUsed = (transport: string | undefined): boolean => ["tcp", "udp", "udplite", "sctp", "dccp", "6", "17", "136", "132", "33"].includes(transport ?? "");
const portIn = (text: string): number => {
  if (!text) throw new Flaw("Il manque un port avant ou après une virgule");
  if (!/^\d+$/.test(text)) throw new Flaw(`${text} n’est pas un port`);
  if (Number(text) > 65_535) throw new Flaw("Les ports vont de 0 à 65535");
  return Number(text);
};
/** `22`, `80,443`, `8000:8100`, or a service as the server names it: `ssh`. Empty: every port. @returns what to send */
export function portsInRule(typed: string): string {
  if (!typed.trim()) return "";
  let count = 0;
  const parts = typed.split(",").map(part => part.trim()).map(part => {
    // People also write a range with a dash.
    const range = part.match(/^(\d+)\s*[:-]\s*(\d+)$/);
    count += range ? 2 : 1;
    if (range) {
      const first = portIn(range[1]!), last = portIn(range[2]!);
      if (first > last) throw new Flaw("La plage finit avant de commencer");
      return `${first}:${last}`;
    }
    return /^[a-z][a-z0-9-]*$/.test(part) ? part : String(portIn(part));
  });
  if (count > 15) throw new Flaw("15 ports au plus, et une plage compte pour deux");
  return parts.join(",");
}
/** Whether a port is one of these. Of names, only a few are known here: the server has its own list. */
export const portsCover = (text: string, port: number): Guess =>
  most(text.split(",").map(part => {
    const named: Record<string, number> = { ssh: 22, http: 80, https: 443, domain: 53 }, ends = part.split(":").map(Number);
    return ends.some(Number.isNaN) ? (named[part] === undefined ? guess.unsure : surely(named[part] === port)) : surely(ends[0]! <= port && port <= ends.at(-1)!);
  }));
/** In a sentence: `80 et 443`, `8000 à 8100`. */
export const spokenPorts = (text: string): string => spokenList(text.replaceAll(":", " à ").split(","));

/** A name for addresses: `bureau`. The name of a security group has 18 letters at most. */
export function checkedName(typed: string, others: string[], longest = 64): string {
  const name = typed.trim();
  if (!/^[a-z][\w-]{1,63}$/i.test(name)) throw new Flaw("Une lettre d’abord, puis des lettres, des chiffres, - ou _");
  if (others.some(other => other.toLowerCase() === name.toLowerCase())) throw new Flaw(`${name} existe déjà`);
  if (name.length > longest) throw new Flaw(`${longest} lettres au plus`);
  return name;
}
