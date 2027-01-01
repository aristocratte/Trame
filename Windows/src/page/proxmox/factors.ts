import * as v from "valibot";
import type { Link } from "../servers/link.ts";
import { flag, number, text } from "./loose.ts";

const kinds = { /** The codes of an application, that change every thirty seconds. */ totp: "codes", /** A key, a fingerprint: what a browser asks for. */ webauthn: "passkey", u2f: "u2f", yubico: "yubico", /** Codes to keep on paper, each good for once. */ recovery: "recovery" } as const;
export type FactorKind = (typeof kinds)[keyof typeof kinds];
/** What somebody is asked for after his password. @property id `totp:3f2a…`, `recovery` */
export type Factor = { id: string; kind: FactorKind; comment: string; madeAt: number | undefined; isOn: boolean };
/** An account that has some. @property areCodesLocked after too many wrong codes: those of an application are refused until somebody unlocks them @property lockedUntil after even more: all of them are refused until then */
export type Guarded = { user: string; factors: Factor[]; areCodesLocked: boolean; lockedUntil: number | undefined };
export const isLocked = ({ areCodesLocked, lockedUntil = 0 }: Guarded): boolean => areCodesLocked || lockedUntil > Date.now() / 1000;

const Entries = v.array(v.object({
  userid: text, "totp-locked": v.nullish(flag, false), "tfa-locked-until": v.nullish(number),
  entries: v.array(v.object({ id: text, type: text, description: v.nullish(text, ""), created: v.nullish(number), enable: v.nullish(flag, true) })),
}));
/** Only those who have some. */
export const readingFactors = (link: Link): Promise<Guarded[]> =>
  link.get(["access", "tfa"], answer => v.parse(Entries, answer).map((entry): Guarded => ({
    user: entry.userid, areCodesLocked: entry["totp-locked"], lockedUntil: entry["tfa-locked-until"] ?? undefined,
    // One this version does not know cannot be spoken of.
    factors: entry.entries.flatMap(({ id, type, description, created, enable }) => (type in kinds ? [{ id, kind: kinds[type as keyof typeof kinds], comment: description, madeAt: created ?? undefined, isOn: enable }] : [])),
  })).filter(({ factors }) => factors.length).sort((a, b) => a.user.localeCompare(b.user, "fr", { numeric: true })));

/** The only one of these that Proxmox takes from a token. */
export const unlockFactors = async (link: Link, user: string): Promise<void> => void (await link.send("PUT", ["access", "users", user, "unlock-tfa"]));
/** He then enters with his password alone, when it was his last one. */
export const removeFactor = async (link: Link, user: string, id: string): Promise<void> => void (await link.sendAsRoot("DELETE", ["access", "tfa", user, id]));
export const turnFactor = async (link: Link, user: string, id: string, isOn: boolean): Promise<void> => void (await link.sendAsRoot("PUT", ["access", "tfa", user, id], { enable: isOn ? "1" : "0" }));

/** What an application and Proxmox share, for the same codes to come out of both: `JBSWY3DPEHPK3PXP…`, 160 bits, five to a letter. It is shown while it is set up, and kept nowhere. */
export const newSeed = (): string => Array.from(crypto.getRandomValues(new Uint8Array(32)), byte => "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"[byte % 32]).join("");
/** What the picture says to the application: `otpauth://totp/aris:root@pam?secret=…` */
export const linkOf = (seed: string, user: string, server: string): string => `otpauth://totp/${encodeURIComponent(server)}:${encodeURIComponent(user)}?secret=${seed}&issuer=${encodeURIComponent(server)}&algorithm=SHA1&digits=6&period=30`;
/** @param code what the application shows now. It proves that both have the same seed. */
export const addCodes = async (link: Link, user: string, server: string, seed: string, name: string, code: string): Promise<void> => void (await link.sendAsRoot("POST", ["access", "tfa", user], { type: "totp", description: name, totp: linkOf(seed, user, server), value: code.replace(/\s/g, "") }));
/** Ten codes, told this once. Proxmox refuses while there are some already. */
export const makeRecoveryCodes = async (link: Link, user: string): Promise<string[]> => v.parse(v.object({ recovery: v.array(text) }), await link.sendAsRoot("POST", ["access", "tfa", user], { type: "recovery" })).recovery;
