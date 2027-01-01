const alphabet = "./0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz", nothing = new Uint8Array();
const digest = async (parts: Uint8Array[]): Promise<Uint8Array> => {
  const all = new Uint8Array(parts.reduce((sum, { length }) => sum + length, 0));
  let at = 0;
  for (const part of parts) {
    all.set(part, at);
    at += part.length;
  }
  return new Uint8Array(await crypto.subtle.digest("SHA-512", all));
};
/** The same bytes again and again. */
const fill = (count: number, bytes: Uint8Array) => Uint8Array.from({ length: count }, (_, index) => bytes[index % bytes.length]!);
const letters = (count: number, bytes: number[]) => { const bits = bytes.reduce((sum, byte) => sum * 256 + byte, 0); return Array.from({ length: count }, (_, rank) => alphabet[Math.floor(bits / 64 ** rank) % 64]).join(""); };
const newSalt = () => Array.from(crypto.getRandomValues(new Uint8Array(16)), byte => alphabet[byte % 64]).join("");

/**
 * A password the way Linux keeps one, which nobody can read back: `$6$k8Zr.w/Q2mXa$…`
 *
 * SHA-512 five thousand times over. What is mixed with what is laid down in https://www.akkadia.org/drepper/SHA-crypt.txt
 */
export async function encrypted(typed: string, pepper = newSalt()): Promise<string> {
  const password = new TextEncoder().encode(typed), salt = new TextEncoder().encode(pepper), mixture = await digest([password, salt, password]), parts: Uint8Array[] = [password, salt, fill(password.length, mixture)];
  for (let length = password.length; length > 0; length = Math.floor(length / 2)) parts.push(length % 2 === 1 ? mixture : password);
  let result = await digest(parts);
  const longPassword = fill(password.length, await digest(Array<Uint8Array>(password.length).fill(password))), longSalt = fill(salt.length, await digest(Array<Uint8Array>(16 + result[0]!).fill(salt)));
  for (let round = 0; round < 5000; round += 1) {
    const isOdd = round % 2 === 1;
    result = await digest([isOdd ? longPassword : result, round % 3 === 0 ? nothing : longSalt, round % 7 === 0 ? nothing : longPassword, isOdd ? result : longPassword]);
  }
  // Three bytes make four letters. They are taken from each third in turn, and the last byte is alone.
  const spelled = Array.from({ length: 21 }, (_, place) => letters(4, [0, 1, 2].map(third => result[place + 21 * ((place + third) % 3)]!))).join("") + letters(2, [result[63]!]);
  return `$6$${pepper}$${spelled}`;
}
