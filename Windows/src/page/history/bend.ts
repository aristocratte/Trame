import { useEffect, useLayoutEffect, useRef, useState } from "react";
import type { Point } from "./curve.ts";

type Shapes = Point[][][];

const duration = 340, samples = 72;
const ease = (share: number) => 1 - (1 - share) ** 3;

/**
 * Bends the lines of a chart into the next ones when what it shows changes. What only moves on with time is drawn as it is.
 * @param shapes the stretches of each line, in shares of the chart
 * @param subject what they are about
 */
export function useBend(shapes: Shapes, subject: string): Shapes {
  const shown = useRef({ shapes, subject }), [bent, setBent] = useState<{ shapes: Shapes; subject: string }>();

  useLayoutEffect(() => {
    const before = shown.current;
    shown.current = { shapes, subject };
    if (before.subject === subject || window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    const from = shapes.map((_, line) => levels(before.shapes[line] ?? [])), to = shapes.map(stretches => levels(stretches)), start = performance.now();
    let frame = 0;
    const draw = (now: number) => {
      const share = Math.min(1, (now - start) / duration);
      if (share === 1) return setBent(undefined);
      setBent({ subject, shapes: to.map((line, index) => [line.map((y, rank) => ({ x: rank / (samples - 1), y: from[index]![rank]! + (y - from[index]![rank]!) * ease(share) }))]) });
      frame = requestAnimationFrame(draw);
    };
    draw(start);
    return () => cancelAnimationFrame(frame);
    // Only another subject starts it: new measures do not.
  }, [subject]);

  useEffect(() => {
    shown.current = { shapes, subject };
  });
  return bent?.subject === subject ? bent.shapes : shapes;
}

/** How high the lines are at regular places, on the ground where there is none. */
function levels(stretches: Point[][]): number[] {
  return Array.from({ length: samples }, (_, rank) => {
    const x = rank / (samples - 1);
    for (const stretch of stretches) {
      const next = stretch.findIndex(point => point.x >= x), after = stretch[next], before = stretch[next - 1];
      if (after && before) return before.y + ((after.y - before.y) * (x - before.x)) / (after.x - before.x);
      if (after && after.x - x < 0.002) return after.y;
    }
    return 1;
  });
}
