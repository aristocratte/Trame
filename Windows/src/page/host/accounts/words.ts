import { BookOpen, FileKey, Globe, KeyRound, ListOrdered, type LucideIcon, Server, Smartphone, SquareTerminal, CircleQuestionMark } from "lucide-react";
import { type Meaning, meaningOf } from "../../access/meaning.ts";
import { placeTitle } from "../../access/places.ts";
import { fullDay } from "../../design/format.ts";
import { type Account, type Accounts, accountOf, administrator, type Grant, grantsFor, type Holder, isSameHolder, type Lockout, passwordLengths, privilegesOf } from "../../proxmox/accounts.ts";
import type { Machine } from "../../proxmox/cluster.ts";
import type { FactorKind } from "../../proxmox/factors.ts";
import type { Pool } from "../../proxmox/pools.ts";
import type { RealmKind } from "../../proxmox/realms.ts";

export const now = (): number => Date.now() / 1000;
/** Without an end, never. */
export const isOver = (end: number | undefined): boolean => end !== undefined && end <= now();
/** « Jusqu’au 3 mars 2027 », « Fini depuis le 3 mars 2027 » */
export const endWords = (end: number | undefined): string | undefined => (end === undefined ? undefined : `${isOver(end) ? "Fini depuis le" : "Jusqu’au"} ${fullDay(end)}`);
/** Whether it enters now, as far as it is concerned. */
export const enters = ({ isOn, end }: Account): boolean => isOn && !isOver(end);
export const turned = ({ end, ...account }: Account, isOn: boolean): Account => ({ ...account, isOn, end: isOn && isOver(end) ? undefined : end });
/** Who it is, for whoever does not know the account by its name. Nothing when nobody has said. */
export const aboutOf = ({ firstName, lastName, comment }: Account): string | undefined => [firstName, lastName].filter(Boolean).join(" ") || comment || undefined;
export const realmOf = (user: string): string => user.slice(user.lastIndexOf("@") + 1);

/** Under a command that cannot be used, and next to what cannot be sent. */
export const lockoutWords: Record<Lockout, string> = { ownToken: "Trame s’en sert", ownAccount: "Trame s’en sert", ownRights: "Trame n’aurait plus aucun droit", lastAdministrator: "Plus personne ne pourrait administrer le serveur", root: "Proxmox ne va pas sans lui" };

/** Nothing when the role is not there any more. */
export const grantMeaning = ({ roles }: Accounts, { role, path }: Grant): Meaning | undefined => { const own = roles.find(({ name }) => name === role); return own && meaningOf(own, roles, path); };

/** What somebody can really do, in one line, and not only what is written: the most he can, and where. A token never gets more than its account. */
export function summaryFor(accounts: Accounts, holder: Holder, machines: Machine[], pools: Pool[]): { title: string; detail?: string; share: number } {
  // Never written anywhere, and always true.
  if (isSameHolder(holder, administrator)) return { title: "Tout contrôler", detail: "Administrateur du serveur, toujours", share: 1 };
  // What a token was given on the whole server may only count where its account has something. Of root, nothing is written anywhere.
  const account = accountOf(holder), paths = new Set(["/", ...[...grantsFor(accounts, holder), ...(account ? grantsFor(accounts, { is: "user", name: account }) : [])].map(({ path }) => path)]);
  const given = [...paths].sort().flatMap(path => { const privileges = [...privilegesOf(accounts, holder, path, pools)]; return privileges.length ? [{ path, meaning: meaningOf({ name: "", privileges }, accounts.roles, path) }] : []; });
  if (!given.length) return { title: "Aucun accès", share: 0 };
  const { meaning: most } = given.reduce((a, b) => (b.meaning.share > a.meaning.share ? b : a)), alike = given.filter(({ meaning }) => meaning.title === most.title), others = given.length - alike.length, places = alike.map(({ path }) => placeTitle(path, machines)).join(", ");
  return { title: most.title, detail: others ? `${places}\u2003et ${others} ${others > 1 ? "autres" : "autre"} accès` : places, share: most.share };
}
/** What a token does not get of all that is given to it. Nothing when it gets everything, or when it is no token. */
export function limitOf(accounts: Accounts, holder: Holder, pools: Pool[]): string | undefined {
  const account = holder.is === "token" ? accountOf(holder) : undefined;
  if (!account || accounts.grants.filter(grant => isSameHolder(grant.holder, holder)).every(({ role, path }) => new Set(accounts.roles.find(({ name }) => name === role)?.privileges).isSubsetOf(privilegesOf(accounts, { is: "user", name: account }, path, pools)))) return undefined;
  return summaryFor(accounts, holder, [], pools).share ? `Limité par ${account}, qui n’a pas tout cela` : `Sans effet\u00A0: ${account} n’a pas cet accès lui-même`;
}

/** What Proxmox takes as the name of a group, of a role or of a pool. */
export const nameFlaw = (name: string, taken: string[], extra = ""): string | undefined => (!name ? undefined : taken.includes(name) ? "Ce nom est déjà pris" : [...name].every(letter => /[a-z0-9]/i.test(letter) || `-_.${extra}`.includes(letter)) ? undefined : "Lettres sans accent, chiffres, points et tirets");
/** Nothing typed is not wrong. */
export const passwordFlaw = (password: string): string | undefined => (password && password.length < passwordLengths.least ? `${passwordLengths.least} caractères au moins` : password.length > passwordLengths.most ? `${passwordLengths.most} caractères au plus` : undefined);

export const realmWords: Record<RealmKind, { title: string; icon: LucideIcon }> = {
  pam: { title: "Linux du serveur", icon: SquareTerminal }, pve: { title: "Proxmox", icon: Server }, ldap: { title: "LDAP", icon: BookOpen }, ad: { title: "Active Directory", icon: BookOpen }, openid: { title: "OpenID Connect", icon: Globe }, other: { title: "Autre", icon: CircleQuestionMark },
};
export const factorWords: Record<FactorKind, { title: string; icon: LucideIcon }> = {
  codes: { title: "Codes d’une application", icon: Smartphone }, passkey: { title: "Clé d’accès", icon: FileKey }, u2f: { title: "Clé de sécurité", icon: KeyRound }, yubico: { title: "YubiKey", icon: KeyRound }, recovery: { title: "Codes de secours", icon: ListOrdered },
};
