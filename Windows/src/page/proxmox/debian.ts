/** `1:9.18.28-1~deb12u2` is version 9.18.28 as its authors call it, packaged for the first time, for the second numbering of the package. */
function partsOf(version: string): { epoch: number; upstream: string; revision: string } {
  const colon = version.indexOf(":"), rest = version.slice(colon + 1), dash = rest.lastIndexOf("-");
  return { epoch: colon < 0 ? 0 : Number(version.slice(0, colon)) || 0, upstream: dash < 0 ? rest : rest.slice(0, dash), revision: dash < 0 ? "" : rest.slice(dash + 1) };
}
/** Letters come before the other signs, and a tilde before everything, even the end: `1.0~rc1` is older than `1.0`. */
const rankOf = (letter: string | undefined): number => (!letter || /\d/.test(letter) ? 0 : letter === "~" ? -1 : /[a-z]/i.test(letter) ? letter.charCodeAt(0) : letter.charCodeAt(0) + 256);
/** Words and numbers in turn. */
function compared(one: string, other: string): number {
  for (let [a, b] = [one, other]; a || b; ) {
    while ((a && /^\D/.test(a)) || (b && /^\D/.test(b))) {
      const difference = rankOf(a[0]) - rankOf(b[0]);
      if (difference) return difference;
      [a, b] = [a.slice(1), b.slice(1)];
    }
    const number = a.match(/^\d*/)![0], otherNumber = b.match(/^\d*/)![0], difference = Number(number) - Number(otherNumber);
    if (difference) return difference;
    [a, b] = [a.slice(number.length), b.slice(otherNumber.length)];
  }
  return 0;
}
/** In the order dpkg puts versions in: under 0 when the first is older. */
export function compareVersions(one: string, other: string): number {
  const a = partsOf(one), b = partsOf(other);
  return a.epoch - b.epoch || compared(a.upstream, b.upstream) || compared(a.revision, b.revision);
}
/** The same without the number of times it was built from the same source: `1.10.0-3+b1` comes from `1.10.0-3`. */
export const sourceOf = (version: string): string => version.replace(/\+b\d+$/, "");
/** Without the number before the colon, which only serves dpkg. */
export const shortVersion = (version: string): string => version.replace(/^\d+:/, "");
