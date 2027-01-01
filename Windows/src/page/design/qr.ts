/** For each version from 1: how many bytes correct the others in a block, and how many blocks there are, when up to 15 % of the picture may be lost. */
const corrections = [10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24], blockCounts = [1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10];

function bytesIn(version: number): number {
  const aligned = Math.floor(version / 7) + 2, modules = (16 * version + 128) * version + 64 - (version > 1 ? (25 * aligned - 10) * aligned - 55 : 0) - (version > 6 ? 36 : 0);
  return Math.floor(modules / 8);
}
/** Of two bytes, in the field the correction is counted in. */
function times(x: number, y: number): number {
  let product = 0;
  for (let bit = 7; bit >= 0; bit -= 1) product = (product << 1) ^ ((product >>> 7) * 0x11d) ^ (((y >>> bit) & 1) * x);
  return product;
}
function divisorOf(degree: number): number[] {
  const divisor = [...Array<number>(degree - 1).fill(0), 1];
  for (let step = 0, root = 1; step < degree; step += 1, root = times(root, 2)) for (let index = 0; index < degree; index += 1) divisor[index] = times(divisor[index]!, root) ^ (divisor[index + 1] ?? 0);
  return divisor;
}
function remainderOf(data: number[], divisor: number[]): number[] {
  let rest = Array<number>(divisor.length).fill(0);
  for (const byte of data) {
    const factor = byte ^ rest[0]!;
    rest = [...rest.slice(1), 0].map((value, index) => value ^ times(divisor[index]!, factor));
  }
  return rest;
}

/** What is said, cut in blocks that each carry what corrects them, one byte of each in turn. */
function wordsFor(said: Uint8Array, version: number): number[] {
  const correction = corrections[version - 1]!, count = blockCounts[version - 1]!, all = bytesIn(version), room = all - correction * count, bits: number[] = [], push = (value: number, length: number) => { for (let bit = length - 1; bit >= 0; bit -= 1) bits.push((value >>> bit) & 1); };
  push(4, 4);
  push(said.length, version < 10 ? 8 : 16);
  for (const byte of said) push(byte, 8);
  push(0, Math.min(4, room * 8 - bits.length));
  push(0, (8 - (bits.length % 8)) % 8);
  for (let filler = 0xec; bits.length < room * 8; filler ^= 0xec ^ 0x11) push(filler, 8);
  const bytes = Array.from({ length: room }, (_, index) => bits.slice(index * 8, index * 8 + 8).reduce((byte, bit) => (byte << 1) | bit, 0)), short = Math.floor(all / count) - correction, shortBlocks = count - (all % count), divisor = divisorOf(correction);
  const blocks = Array.from({ length: count }, (_, index) => { const start = index * short + Math.max(0, index - shortBlocks), data = bytes.slice(start, start + short + (index >= shortBlocks ? 1 : 0)); return { data, rest: remainderOf(data, divisor) }; });
  return [...Array.from({ length: short + 1 }, (_, index) => blocks.flatMap(({ data }) => data[index] ?? [])).flat(), ...Array.from({ length: correction }, (_, index) => blocks.map(({ rest }) => rest[index]!)).flat()];
}

const masks: ((x: number, y: number) => boolean)[] = [
  (x, y) => (x + y) % 2 === 0, (_, y) => y % 2 === 0, x => x % 3 === 0, (x, y) => (x + y) % 3 === 0, (x, y) => (Math.floor(x / 3) + Math.floor(y / 2)) % 2 === 0, (x, y) => ((x * y) % 2) + ((x * y) % 3) === 0, (x, y) => (((x * y) % 2) + ((x * y) % 3)) % 2 === 0,
  (x, y) => (((x + y) % 2) + ((x * y) % 3)) % 2 === 0,
];
/** How hard it is to read, by the four rules of the standard. */
function difficultyOf(rows: boolean[][]): number {
  const side = rows.length, columns = rows.map((_, x) => rows.map(row => row[x]!)), dark = rows.flat().filter(Boolean).length;
  let sum = Math.floor(Math.abs(dark * 20 - side * side * 10) / (side * side)) * 10;
  for (const line of [...rows, ...columns]) {
    const text = line.map(Number).join("");
    for (const [run] of text.matchAll(/0{5,}|1{5,}/g)) sum += run.length - 2;
    sum += 40 * [...text.matchAll(/(?=10111010000|00001011101)/g)].length;
  }
  for (let y = 1; y < side; y += 1) for (let x = 1; x < side; x += 1) if (rows[y]![x] === rows[y - 1]![x] && rows[y]![x] === rows[y]![x - 1] && rows[y]![x] === rows[y - 1]![x - 1]) sum += 3;
  return sum;
}

/** The squares of a QR code, row by row, without the white around it. */
export function qrOf(text: string): boolean[][] {
  const said = new TextEncoder().encode(text), version = corrections.findIndex((correction, index) => 4 + (index < 9 ? 8 : 16) + said.length * 8 <= (bytesIn(index + 1) - correction * blockCounts[index]!) * 8) + 1;
  if (!version) throw new Error("too long for a picture");
  const side = version * 4 + 17, rows = Array.from({ length: side }, () => Array<boolean>(side).fill(false)), isFixed = rows.map(row => [...row]);
  const put = (x: number, y: number, isDark: boolean) => { if (x >= 0 && y >= 0 && x < side && y < side) [rows[y]![x], isFixed[y]![x]] = [isDark, true]; };
  const square = (x: number, y: number, reach: number, isDark: (distance: number) => boolean) => { for (let dy = -reach; dy <= reach; dy += 1) for (let dx = -reach; dx <= reach; dx += 1) put(x + dx, y + dy, isDark(Math.max(Math.abs(dx), Math.abs(dy)))); };
  for (let index = 0; index < side; index += 1) { put(6, index, index % 2 === 0); put(index, 6, index % 2 === 0); }
  for (const [x, y] of [[3, 3], [side - 4, 3], [3, side - 4]] as const) square(x, y, 4, distance => distance !== 2 && distance !== 4);
  const aligned = version > 1 ? Math.floor(version / 7) + 2 : 0, step = Math.ceil((version * 4 + 4) / (aligned * 2 - 2)) * 2, places = aligned ? [6, ...Array.from({ length: aligned - 1 }, (_, index) => side - 7 - step * (aligned - 2 - index))] : [], last = places.length - 1;
  places.forEach((x, column) => places.forEach((y, row) => { if (!((column === 0 && row === 0) || (column === 0 && row === last) || (column === last && row === 0))) square(x, y, 2, distance => distance !== 1); }));
  const signed = (value: number, degree: number, generator: number) => { let rest = value; for (let index = 0; index < degree; index += 1) rest = (rest << 1) ^ ((rest >>> (degree - 1)) * generator); return (value << degree) | rest; };
  if (version > 6) { const bits = signed(version, 12, 0x1f25); for (let index = 0; index < 18; index += 1) { const isDark = ((bits >>> index) & 1) === 1, near = Math.floor(index / 3), far = side - 11 + (index % 3); put(far, near, isDark); put(near, far, isDark); } }
  const sign = (mask: number) => {
    const bits = signed(mask, 10, 0x537) ^ 0x5412, at = (index: number) => ((bits >>> index) & 1) === 1;
    for (let index = 0; index < 6; index += 1) put(8, index, at(index));
    put(8, 7, at(6)); put(8, 8, at(7)); put(7, 8, at(8));
    for (let index = 9; index < 15; index += 1) put(14 - index, 8, at(index));
    for (let index = 0; index < 8; index += 1) put(side - 1 - index, 8, at(index));
    for (let index = 8; index < 15; index += 1) put(8, side - 15 + index, at(index));
    put(8, side - 8, true);
  };
  sign(0);
  const words = wordsFor(said, version);
  // Two columns at a time from the right, up then down, around what is fixed.
  for (let index = 0, right = side - 1; right >= 1; right -= 2) {
    if (right === 6) right = 5;
    for (let line = 0; line < side; line += 1) for (const x of [right, right - 1]) {
      const y = ((right + 1) & 2) === 0 ? side - 1 - line : line;
      if (isFixed[y]![x] || index >= words.length * 8) continue;
      rows[y]![x] = ((words[index >>> 3]! >>> (7 - (index & 7))) & 1) === 1;
      index += 1;
    }
  }
  const turn = (mask: number) => rows.forEach((row, y) => row.forEach((isDark, x) => { if (!isFixed[y]![x]) row[x] = isDark !== masks[mask]!(x, y); }));
  let best = { mask: 0, difficulty: Number.POSITIVE_INFINITY };
  for (let mask = 0; mask < 8; mask += 1) {
    turn(mask);
    sign(mask);
    const difficulty = difficultyOf(rows);
    if (difficulty < best.difficulty) best = { mask, difficulty };
    turn(mask);
  }
  turn(best.mask);
  sign(best.mask);
  return rows;
}
