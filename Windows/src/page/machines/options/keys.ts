/** A key that opens the machine, as OpenSSH writes its public half: `ssh-ed25519 AAAAC3Nz… aris@macbook`. @property comment whose it is, when somebody wrote it down */
export type PublicKey = { algorithm: string; blob: Uint8Array<ArrayBuffer>; comment: string };

/** Those that begin alike go from the longest to the shortest. */
const names: [start: string, name: string][] = [["ssh-ed25519", "Ed25519"], ["ssh-rsa", "RSA"], ["ecdsa-sha2-", "ECDSA"], ["sk-ssh-ed25519", "Ed25519 sur clé de sécurité"], ["sk-ecdsa-sha2-", "ECDSA sur clé de sécurité"], ["ssh-dss", "DSA"]];

/** Each part comes after its length, on four bytes. */
function partsOf(blob: Uint8Array<ArrayBuffer>): Uint8Array<ArrayBuffer>[] | undefined {
  const view = new DataView(blob.buffer, blob.byteOffset, blob.byteLength), parts: Uint8Array<ArrayBuffer>[] = [];
  for (let at = 0; at < blob.length; ) {
    const end = at + 4 <= blob.length ? at + 4 + view.getUint32(at) : Number.POSITIVE_INFINITY;
    if (end > blob.length) return undefined;
    parts.push(blob.subarray(at + 4, end));
    at = end;
  }
  return parts;
}

/** Nothing for a private key, half a key, or anything else. */
export function readKey(line: string): PublicKey | undefined {
  const [, algorithm = "", body = "", comment = ""] = line.trim().match(/^(\S+)\s+(\S+)(?:\s+(.*))?$/) ?? [];
  if (!names.some(([start]) => algorithm.startsWith(start)) || !/^[a-z0-9+/]+=*$/i.test(body)) return undefined;
  try {
    const blob = Uint8Array.from(atob(body), letter => letter.charCodeAt(0)), parts = partsOf(blob);
    // The key says again what it is. One that was cut on the way here does not hold together.
    return parts && parts.length > 1 && new TextDecoder().decode(parts[0]) === algorithm ? { algorithm, blob, comment: comment.trim() } : undefined;
  } catch {
    return undefined;
  }
}

/** `Ed25519`, `RSA 4096`, `ECDSA 256`. */
export function kindOf({ algorithm, blob }: PublicKey): string {
  const name = names.find(([start]) => algorithm.startsWith(start))?.[1] ?? algorithm;
  if (algorithm === "ssh-rsa") {
    // The last part is the modulus. A zero goes first when it would look negative otherwise.
    const part = partsOf(blob)?.at(-1) ?? new Uint8Array(), modulus = part[0] === 0 ? part.subarray(1) : part;
    return `${name} ${modulus.length * 8 - Math.clz32(modulus[0] ?? 0) + 24}`;
  }
  return algorithm.includes("nistp") ? `${name} ${algorithm.split("@")[0]!.slice(-3)}` : name;
}

/** `SHA256:…`, as `ssh-keygen -l` shows it. */
export async function fingerprintOf({ blob }: PublicKey): Promise<string> {
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", blob));
  return `SHA256:${btoa(String.fromCharCode(...digest)).replaceAll("=", "")}`;
}

const linesOf = (text: string) => text.split(/\r?\n/).map(line => line.trim()).filter(Boolean);

/** Takes one key or several, each on its line. All of them, or nothing when one is wrong. */
export const readKeys = (typed: string): string[] | undefined => {
  const lines = linesOf(typed);
  return lines.length && lines.every(readKey) ? lines : undefined;
};

/** The keys of a machine, one a line. A line nobody can read stays as it is, and so does the end: adding a key and taking it away again changes nothing. */
export const keyLines = linesOf;
const written = (lines: string[], before: string) => (lines.length ? lines.join("\n") + (before.endsWith("\n") ? "\n" : "") : "");
export const withoutKey = (text: string, index: number): string => written(linesOf(text).toSpliced(index, 1), text);
export function withKeys(text: string, added: string[]): string {
  const same = (line: string) => readKey(line)?.blob.join(), known = new Set(linesOf(text).map(same));
  return written([...linesOf(text), ...added.filter(line => !known.has(same(line)))], text);
}
