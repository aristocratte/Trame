import { amount, number } from "../../design/format.ts";
import { type Cluster, loadOf, type Machine } from "../../proxmox/cluster.ts";
import { readMemory, sayMemory } from "./memory.ts";

// What a host shares out between its machines, and the bar that shows it.

/** Threads are handed out several at a time when a machine has several sockets, memory by whole pages, in bytes. */
export type Good = { is: "threads" | "memory"; by: number };

const mebibyte = 1024 ** 2, gibibyte = 1024 ** 3;

/** Steps that grow with the amount: 128 Mo up to 1 Go, 256 up to 4, 512 up to 16, then whole Go. Never less than a page. */
function detent({ is, by }: Good, isWithin: (limit: number) => boolean): number {
  const [, step] = ([[1, 128], [4, 256], [16, 512]] as const).find(([limit]) => isWithin(limit * gibibyte)) ?? [0, 1024];
  return is === "threads" ? by : Math.max(by, step * mebibyte);
}
export const nearest = (good: Good, wanted: number): number => {
  const step = detent(good, limit => wanted <= limit);
  return Math.round(wanted / step) * step;
};
const nextAfter = (good: Good, from: number) => {
  const step = detent(good, limit => from < limit);
  return (Math.floor(from / step) + 1) * step;
};
const previousBefore = (good: Good, from: number) => {
  const step = detent(good, limit => from <= limit);
  return Math.max(0, (Math.ceil(from / step) - 1) * step);
};

/** Proxmox refuses less. */
export const leastOf = ({ is, by }: Good): number => (is === "threads" ? by : Math.max(by, 16 * mebibyte));
/** What the marks under a bar count: threads, or Go. */
const unitOf = ({ is }: Good) => (is === "threads" ? 1 : gibibyte);

/** `6 cœurs`, `1,5 Go`: exactly what a machine is given. */
export const figure = ({ is }: Good, given: number): string => (is === "threads" ? `${given} ${given < 2 ? "cœur" : "cœurs"}` : sayMemory(given));
/** `3 threads`, `1,1 Go`: how much of a host, close enough to be read. */
const spoken = ({ is }: Good, part: number) => (is === "threads" ? `${part}\u00A0${part < 2 ? "thread" : "threads"}` : amount(part));
/** What nobody has, or what is missing when more is promised than there is. In the future as long as the machine does not run with it. */
export function balance(good: Good, left: number, isNow: boolean): string {
  if (left === 0) return isNow ? "Il ne reste rien" : "Il ne restera rien";
  const verb = left > 0 ? (isNow ? "Il reste" : "Il restera") : isNow ? "Il manque" : "Il manquera";
  return `${verb} ${spoken(good, Math.abs(left))}`;
}

type Share = { id: number; name: string; amount: number };
/** @property total nothing when the host does not answer @property others the other machines that are on, biggest share first: one that is off has been given nothing for now */
export type Supply = { good: Good; total: number | undefined; others: Share[] };

export function supplyOf(good: Good, machine: Machine, { nodes, machines }: Cluster): Supply {
  const load = nodes.find(({ id }) => id === machine.node)?.load, isThreads = good.is === "threads";
  return {
    good, total: load && (isThreads ? load.cores : load.memory.total),
    others: machines.filter(other => other.node === machine.node && other.id !== machine.id && loadOf(other)).map(({ id, name, limits }) => ({ id, name, amount: isThreads ? limits.cores : limits.memory })).sort((a, b) => b.amount - a.amount || a.id - b.id),
  };
}
const givenToOthers = ({ others }: Supply) => others.reduce((sum, other) => sum + other.amount, 0);
/** Below zero when more is promised than there is. Proxmox allows it. */
export const leftAfter = (supply: Supply, given: number): number | undefined => (supply.total === undefined ? undefined : supply.total - givenToOthers(supply) - given);

/**
 * What a machine gets of its host.
 * @property held what it runs with now: nothing when it is off, and the old amount until a change has reached it
 * @property guaranteed what its host always leaves it, when it may take back the rest
 */
export type Portion = { amount: number; held: number; guaranteed?: number | undefined };

/** What can be stepped or pulled to. It stops on what is guaranteed. Proxmox refuses a machine that alone has more threads than its host, and lets memory go past what there is. */
export function reachOf({ good, total }: Supply, { guaranteed = 0 }: Portion): [least: number, most: number] {
  const least = Math.max(leastOf(good), guaranteed);
  return [least, Math.max(least, good.is === "threads" ? Math.floor((total ?? 8192) / good.by) * good.by : 2 ** 50)];
}
const set = (supply: Supply, portion: Portion, wanted: number): Portion => {
  const [least, most] = reachOf(supply, portion);
  return { ...portion, amount: Math.min(most, Math.max(least, wanted)) };
};
/** To the round amount closest to where the edge is pulled. @param end where the bar stops */
export const pulled = (supply: Supply, portion: Portion, wanted: number, end: number): Portion => {
  const step = detent(supply.good, limit => end <= limit);
  return set(supply, portion, Math.min(nearest(supply.good, wanted), Math.floor(end / step) * step));
};
export const stepped = (supply: Supply, portion: Portion, direction: 1 | -1): Portion => set(supply, portion, (direction > 0 ? nextAfter : previousBefore)(supply.good, portion.amount));
/** Exactly that much, even under what was guaranteed, which then gives way. */
export const given = (supply: Supply, portion: Portion, wanted: number): Portion => {
  const amount = Math.max(leastOf(supply.good), wanted);
  return set(supply, { ...portion, guaranteed: portion.guaranteed === undefined ? undefined : Math.min(portion.guaranteed, amount) }, amount);
};
export const guaranteeing = (supply: Supply, portion: Portion, wanted: number): Portion => ({ ...portion, guaranteed: Math.min(portion.amount, Math.max(leastOf(supply.good), nearest(supply.good, wanted))) });

/** What was typed over an amount. Nothing when it cannot be one. */
export function readAmount({ good, total }: Supply, text: string, instead: number): number | undefined {
  if (good.is === "threads") {
    const digits = text.trim().match(/^\d+/)?.[0];
    return digits === undefined ? undefined : nearest(good, Number(digits));
  }
  const read = readMemory(text, instead, total);
  return read === undefined ? undefined : Math.round(read / good.by) * good.by;
}

/** In points from the left. */
export type Stretch = { start: number; end: number };
/** Its own, whatever happens; what its host may take back; what somebody else has been promised as well; what the host itself does not have. */
export type PieceKind = "kept" | "lent" | "excess" | "beyond";
export type Bar = {
  /** What the whole width stands for: the host, or this machine when it alone asks for more. */
  span: number;
  /** Where the handle is. */
  edge: number;
  guarantee: number | undefined;
  /** What nobody has. */
  free: Stretch | undefined;
  /** What this machine still holds, and will give back. */
  leaving: Stretch | undefined;
  pieces: (Stretch & { kind: PieceKind; held: number })[];
  /** Another machine, or several that are too thin to be told apart. */
  neighbours: (Stretch & { name: string; detail: string })[];
  marks: { at: number; label: string | undefined; isEnd: boolean }[];
  amountAt: (x: number) => number;
};

/** Between two pieces, and between a piece and the middle of a handle. */
const gap = 3, room = 6;

/** This machine starts from the left, the others lean on the right edge, and what nobody has lies in between. @param held what the width stood for when the pull began, so that nothing moves under the pointer */
export function barOf(supply: Supply, portion: Portion, width: number, held = 0): Bar | undefined {
  const { good, total } = supply;
  if (!total || width <= 0) return undefined;
  const span = Math.max(held, total, portion.amount), x = (amount: number) => Math.min(1, Math.max(0, amount / span)) * width, limit = Math.max(0, total - givenToOthers(supply)), { amount: own } = portion;
  // Never so close to the left that nothing shows before it.
  const edge = Math.max(x(own), room + 3), last = edge - room, end = own > limit ? x(limit) : last, kept = Math.min(portion.held, limit);
  // Where its own stops, when its host may take back the rest.
  const mark = portion.guaranteed !== undefined && portion.guaranteed < Math.min(own, limit) ? x(portion.guaranteed) : undefined;
  const heldTo = portion.held < own ? x(portion.held) : Number.POSITIVE_INFINITY;
  const stretches: (Stretch & { kind: PieceKind })[] = [
    { kind: "kept", start: 0, end: mark === undefined ? end : mark - room },
    ...(mark === undefined ? [] : [{ kind: "lent" as const, start: mark + room, end }]),
    ...(own > limit ? [{ kind: "excess" as const, start: limit > 0 ? end + gap : 0, end: Math.min(last, x(total)) }] : []),
    ...(own > total ? [{ kind: "beyond" as const, start: x(total) + gap, end: last }] : []),
  ];

  const isWide = (share: Share) => x(share.amount) >= 12, thin = supply.others.filter(share => !isWide(share)), groups = [...supply.others.filter(isWide).map(share => [share]), ...(thin.length ? [thin] : [])];
  let from = total - givenToOthers(supply);
  const neighbours = groups.flatMap(shares => {
    const start = from, sum = shares.reduce((sum, share) => sum + share.amount, 0);
    from += sum;
    if (from <= own) return [];
    const left = start > own ? x(start) + gap : edge + room;
    return [{ name: shares.length > 1 ? `${shares.length} autres` : shares[0]!.name, detail: `${shares.map(({ name }) => name).join(", ")}\u00A0: ${spoken(good, sum)}`, start: left, end: Math.max(left + 2, x(from)) }];
  });

  // As many marks as can be read, on round amounts, and always the end of the host.
  const unit = unitOf(good);
  let interval = unit;
  while (x(interval) < 72 && interval < span) interval *= 2;
  // Halfway between two figures, when there is something to count there.
  const step = interval > unit ? interval / 2 : interval, stop = x(total), marks: Bar["marks"] = [];
  for (let at = 0; at <= span; at += step) {
    const distance = Math.abs(x(at) - stop);
    if (distance > 1) marks.push({ at: x(at), label: at % interval === 0 && distance >= 50 ? number(at / unit) : undefined, isEnd: false });
  }
  marks.push({ at: stop, label: good.is === "threads" ? String(total) : spoken(good, total), isEnd: true });

  return {
    span, edge, guarantee: portion.guaranteed === undefined ? undefined : x(portion.guaranteed), neighbours, marks: marks.sort((a, b) => a.at - b.at), amountAt: at => (at / width) * span,
    free: own < limit ? { start: edge + room, end: x(limit) } : undefined, leaving: own < kept ? { start: edge + room, end: x(kept) } : undefined,
    pieces: stretches.filter(({ start, end }) => end > start).map(piece => ({ ...piece, held: heldTo - piece.start })),
  };
}
