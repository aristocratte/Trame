// Reads what people type: what Proxmox would take, and what to say of the rest.

/** Why a text will not do, nothing when it will. Empty is right everywhere: nothing is set. */
export type Check = (text: string) => string | undefined;

const isLabel = (text: string) => /^[a-z0-9]([a-z0-9-]*[a-z0-9])?$/i.test(text);
/** `home-lab`, `web.lan`. */
export const isHostName = (text: string): boolean => text.split(".").every(isLabel);

const four: Check = text => {
  const numbers = text.split("."), excess = numbers.find(number => number.length > 3 || Number(number) > 255);
  if (!/^[\d.]*$/.test(text)) return "Des chiffres et des points seulement";
  if (excess) return `${excess} dépasse 255`;
  if (numbers.some(number => /^0\d/.test(number))) return "Pas de zéro devant un nombre";
  return numbers.length === 4 && numbers.every(Boolean) ? undefined : "Quatre nombres séparés par des points";
};

const six: Check = text => {
  if (!/^[\da-f:]*$/i.test(text)) return "Des chiffres, des lettres de a à f et des deux-points";
  const halves = text.split("::"), groups = text.split(":").filter(Boolean);
  if (groups.some(group => group.length > 4)) return "Quatre caractères au plus entre deux-points";
  if (groups.length > 8) return "Huit groupes au plus";
  if (text.includes(":::") || halves.length > 2) return "«\u00A0::\u00A0» ne sert qu’une fois";
  const isWhole = halves.length === 2 ? groups.length < 8 && halves.every(half => !half || half.split(":").every(Boolean)) : groups.length === 8 && text.split(":").length === 8;
  return isWhole ? undefined : "L’adresse n’est pas complète";
};

export type IPVersion = 4 | 6;
/** An address alone: `192.168.1.1`. */
export const hostFlaw = (version: IPVersion, text: string): string | undefined => (text ? (version === 4 ? four : six)(text) : undefined);

/** An address with the length of its network: `192.168.1.74/24`, `2001:db8::5/64`. Proxmox takes no network larger than /8. */
export function addressFlaw(version: IPVersion, text: string): string | undefined {
  if (!text) return undefined;
  const [address = "", length, ...rest] = text.split("/"), flaw = hostFlaw(version, address), longest = version === 4 ? 32 : 128;
  if (flaw || !address) return flaw ?? "L’adresse n’est pas complète";
  if (length === undefined) return `Ajoutez le masque, par exemple ${version === 4 ? "/24" : "/64"}`;
  if (rest.length || !/^\d+$/.test(length) || Number(length) < 8 || Number(length) > longest) return `Le masque va de /8 à /${longest}`;
  const network = version === 4 && Number(length) < 31 ? networkOf(text) : undefined;
  return !network ? undefined : network.host === 0 ? "C’est l’adresse du réseau lui-même" : network.host === network.last ? "C’est l’adresse de diffusion du réseau" : undefined;
}

const valueOf = (address: string): number | undefined => (address && !four(address) ? address.split(".").reduce((value, number) => value * 256 + Number(number), 0) : undefined);

/** `192.168.1.74/24`: the machine 74 of the network 192.168.1.0. @returns `last` the highest address, that reaches everybody */
export function networkOf(text: string): { host: number; last: number; contains: (address: string) => boolean } | undefined {
  const [address = "", length = ""] = text.split("/"), value = valueOf(address);
  if (value === undefined || !/^\d+$/.test(length) || Number(length) > 32) return undefined;
  const size = 2 ** (32 - Number(length)), host = value % size;
  return { host, last: size - 1, contains: other => { const found = valueOf(other); return found !== undefined && found - (found % size) === value - host; } };
}

/** Allowed, and nearly always a mistake: a gateway the machine cannot reach directly. */
export const isDistant = (address: string, gateway: string): boolean => {
  const network = networkOf(address);
  return !!network && !!gateway && !four(gateway) && !network.contains(gateway);
};

/** Also `fe80::1%eth0`: one that only means something on one card. */
export const isAddress = (text: string): boolean => !!text && (!four(text) || (!six(text.split("%")[0]!) && !text.endsWith("%")));

/** What to write for what is typed, nothing when Proxmox would refuse it, and what to say then. */
export type Rule = { read: (text: string) => string | undefined; flaw: string };

const list = (text: string, isRight: (word: string) => boolean) => {
  const words = text.split(/[\s,;]+/).filter(Boolean);
  return words.length && words.every(isRight) ? words.join(" ") : undefined;
};
const two = (text: string | undefined) => (text ?? "0").padStart(2, "0");

export const rules = {
  hostName: { read: text => (isHostName(text) ? text : undefined), flaw: "Lettres, chiffres et tirets seulement" },
  /** `1.1.1.1 2606:4700:4700::1111`, however they are separated. */
  addresses: { read: text => list(text, isAddress), flaw: "Des adresses IP, séparées par des espaces" },
  /** `lan example.org` */
  domains: { read: text => list(text, isHostName), flaw: "Un nom de domaine, comme lan" },
  /** `2026-12-28`, or `2026-12-28 8:30`, which is written `2026-12-28T08:30:00`. */
  moment: {
    read: text => {
      const match = text.match(/^(\d{4})-(\d{1,2})-(\d{1,2})(?:[T ](\d{1,2}):(\d{2})(?::(\d{2}))?)?$/);
      if (!match) return undefined;
      const [, year, month, day, hour, minute, second] = match, date = new Date(Date.UTC(Number(year), Number(month) - 1, Number(day)));
      if (date.getUTCMonth() !== Number(month) - 1 || Number(hour ?? 0) > 23 || Number(minute ?? 0) > 59 || Number(second ?? 0) > 59) return undefined;
      return `${year}-${two(month)}-${two(day)}${hour === undefined ? "" : `T${two(hour)}:${two(minute)}:${two(second)}`}`;
    },
    flaw: "Une date, comme 2026-12-28 08:30",
  },
  uuid: { read: text => (/^[\da-f]{8}(-[\da-f]{4}){3}-[\da-f]{12}$/i.test(text) ? text.toLowerCase() : undefined), flaw: "Un UUID entier, 32 chiffres et lettres de a à f" },
} satisfies Record<string, Rule>;
