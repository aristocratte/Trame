import * as v from "valibot";

/** What a password is traded for. Proxmox takes it for two hours. */
export const Ticket = v.object({ username: v.string(), ticket: v.string(), CSRFPreventionToken: v.string() });
/** Half of one: the account has a second factor. */
export const Challenge = v.object({ username: v.string(), ticket: v.string(), NeedTFA: v.literal(1) });

/** Authenticator apps show `123 456`. */
export const totp = (code: string): string => `totp:${code.replace(/\D/g, "")}`;
