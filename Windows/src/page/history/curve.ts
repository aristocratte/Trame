/** In shares of the width and of the height of a chart, from its top. */
export type Point = { x: number; y: number };

const fixed = (value: number) => Number(value.toFixed(2));

/** A line through every point that never goes past one: it does not invent a peak. */
export function curve(points: Point[]): string {
  const [first] = points;
  if (!first) return "";
  const slopes = points.slice(1).map((point, index) => (point.y - points[index]!.y) / (point.x - points[index]!.x || 1));
  const tangent = (index: number) => {
    const before = slopes[index - 1], after = slopes[index];
    if (before === undefined || after === undefined) return before ?? after ?? 0;
    if (before * after <= 0) return 0;
    const left = points[index]!.x - points[index - 1]!.x, right = points[index + 1]!.x - points[index]!.x;
    const mean = (before * right + after * left) / (left + right);
    return Math.sign(before) * Math.min(Math.abs(before), Math.abs(after), Math.abs(mean) / 2) * 2;
  };
  let path = `M${fixed(first.x)},${fixed(first.y)}`;
  for (let index = 1; index < points.length; index += 1) {
    const from = points[index - 1]!, to = points[index]!, third = (to.x - from.x) / 3;
    path += `C${fixed(from.x + third)},${fixed(from.y + third * tangent(index - 1))} ${fixed(to.x - third)},${fixed(to.y - third * tangent(index))} ${fixed(to.x)},${fixed(to.y)}`;
  }
  return path;
}
