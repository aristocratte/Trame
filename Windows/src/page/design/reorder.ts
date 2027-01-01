import { type CSSProperties, type KeyboardEvent, type PointerEvent, useState } from "react";

type Held = { from: number; to: number; start: number; travel: number; pitch: number };

/** Rows that are dragged into place. Each carries `data-row`, and holds what it is dragged by. @param count only the first ones have a place to change */
export function useReorder(count: number, move: (from: number, to: number) => void) {
  const [held, setHeld] = useState<Held>();

  const grip = (index: number) => ({
    onPointerDown: (event: PointerEvent<HTMLElement>) => {
      const row = event.currentTarget.closest<HTMLElement>("[data-row]"), next = row?.nextElementSibling ?? row?.previousElementSibling;
      if (!row || event.button !== 0) return;
      event.currentTarget.setPointerCapture(event.pointerId);
      const pitch = next ? Math.abs(next.getBoundingClientRect().top - row.getBoundingClientRect().top) : row.offsetHeight;
      setHeld({ from: index, to: index, start: event.clientY, travel: 0, pitch });
    },
    onPointerMove: (event: PointerEvent<HTMLElement>) => {
      if (!held) return;
      const travel = Math.min((count - 1 - held.from) * held.pitch, Math.max(-held.from * held.pitch, event.clientY - held.start));
      setHeld({ ...held, travel, to: held.from + Math.round(travel / held.pitch) });
    },
    onPointerUp: () => {
      if (held && held.to !== held.from) move(held.from, held.to);
      setHeld(undefined);
    },
    onPointerCancel: () => setHeld(undefined),
    onKeyDown: (event: KeyboardEvent<HTMLElement>) => {
      const to = index + ({ ArrowUp: -1, ArrowDown: 1 }[event.key] ?? 0);
      if (to === index || to < 0 || to >= count) return;
      event.preventDefault();
      move(index, to);
    },
  });

  /** The one that is held is under the pointer, the others make room for it. */
  const place = (index: number): CSSProperties => {
    if (!held) return {};
    if (index === held.from) return { translate: `0 ${held.travel}px`, zIndex: 1, position: "relative" };
    const step = index > held.from && index <= held.to ? -1 : index < held.from && index >= held.to ? 1 : 0;
    return { translate: `0 ${step * held.pitch}px`, transition: "translate var(--state)" };
  };
  return { grip, place, held: held?.from };
}

/** The same list, with one thing in another place. */
export const moved = <Item>(items: readonly Item[], from: number, to: number): Item[] => {
  const rest = items.toSpliced(from, 1);
  return rest.toSpliced(to, 0, items[from]!);
};
