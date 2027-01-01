// The round figures on the way up a chart, from zero to its ceiling.

/** `0, 2, 4, 6 %`. Never under 4 %: a machine at rest has to look at rest. */
export const shareMarks = (peak: number): number[] => marks(Math.min(100, Math.max(4, peak * 100)), [1, 2, 5, 10, 20], 0.01);

/** `0, 2, 4, 6 Ko/s`. Never under 1 Ko/s. */
export function speedMarks(speed: number): number[] {
  const peak = Math.max(1024, speed);
  let unit = 1;
  while (peak > unit * 1024) unit *= 1024;
  // Close to the next unit, quarters of it are the round figures: `256, 512, 768 Ko/s, 1 Mo/s`.
  return marks(peak / unit, peak / unit > 800 ? [256] : [0.5, 1, 2, 5, 10, 20, 50, 100, 200], unit);
}

/** `0, 5, 10 Go`: the top is what there is, round or not. */
export function amountMarks(limit: number): number[] {
  if (limit <= 0) return [0, 1];
  let unit = 1;
  while (limit >= unit * 1024) unit *= 1024;
  const total = limit / unit;
  const parts = [4, 3, 2].find(part => Number.isInteger(total / part)) ?? [3, 2].find(part => Number.isInteger((2 * total) / part)) ?? 1;
  return Array.from({ length: parts + 1 }, (_, index) => (limit * index) / parts);
}

/** The first step that goes past the peak in five or less. */
function marks(peak: number, steps: number[], unit: number): number[] {
  const step = steps.find(candidate => peak <= candidate * 5) ?? steps.at(-1)!;
  return Array.from({ length: Math.ceil(peak / step) + 1 }, (_, index) => index * step * unit);
}
