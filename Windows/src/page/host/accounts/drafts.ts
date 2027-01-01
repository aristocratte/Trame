import { hasContents } from "../../access/places.ts";
import { type Account, type Accounts, type AccountsChange, applied, type Grant, grantKey, type Group, type Holder, isSameGrant, isSameHolder, newAccount, type Role, type Token, tokenHolder, wayUp } from "../../proxmox/accounts.ts";
import { newSeed } from "../../proxmox/factors.ts";
import type { Pool } from "../../proxmox/pools.ts";
import type { RealmDefinition } from "../../proxmox/realms.ts";
import { nameFlaw, realmOf } from "./words.ts";

// What is typed in each sheet, kept whole so that it can be opened again when Proxmox refuses it. `origin` is nothing for something new.

const isSame = (a: unknown, b: unknown) => JSON.stringify(a) === JSON.stringify(b);

/** What somebody new may do at once. The rest is given later, place by place. @property level nothing until it is chosen: nobody should be given something without a thought @property machines nothing for wherever it means something */
export type FirstAccess = { level: "none" | "see" | "use" | "everything" | undefined; machines: number[] | undefined };
/** Whether it can be kept to some machines. */
export const hasPlaces = ({ level }: FirstAccess): boolean => level === "see" || level === "use";
export const isChosen = (access: FirstAccess): boolean => access.level !== undefined && !(hasPlaces(access) && access.machines?.length === 0);
export function firstGrants(access: FirstAccess, holder: Holder): Grant[] {
  const { level, machines } = access;
  if (!level || level === "none") return [];
  const { role, everywhere } = { see: { role: "PVEAuditor", everywhere: "/" }, use: { role: "PVEVMUser", everywhere: "/vms" }, everything: { role: "Administrator", everywhere: "/" } }[level];
  return (hasPlaces(access) && machines ? machines.toSorted((a, b) => a - b).map(id => `/vms/${id}`) : [everywhere]).map(path => ({ path, holder, role, reachesBelow: true }));
}

/** @property password of somebody new, where Proxmox keeps it. Empty: only its tokens enter */
export type AccountDraft = { origin: Account | undefined; account: Account; password: string; access: FirstAccess };
export const accountDraft = (account?: Account): AccountDraft => ({ origin: account, account: account ?? newAccount("@pve"), password: "", access: { level: undefined, machines: undefined } });
/** Proxmox keeps the password of its own accounts only. */
export const choosesPassword = ({ origin, account }: AccountDraft): boolean => !origin && realmOf(account.id) === "pve";
export function accountFlaw({ origin, account: { id } }: AccountDraft, { users }: Accounts): string | undefined {
  const name = id.slice(0, id.lastIndexOf("@"));
  if (origin || !name) return undefined;
  if (users.some(user => user.id === id)) return "Ce compte existe déjà";
  return /[\s:/]/.test(name) ? "Sans espace, ni «\u00A0:\u00A0», ni «\u00A0/\u00A0»" : id.length > 64 ? "64 caractères au plus" : undefined;
}
export const mailFlaw = ({ account: { mail } }: AccountDraft): string | undefined => (!mail || /^[^\s@]+@[^\s@]+$/.test(mail) ? undefined : "Une adresse complète");
export const isNewAccountReady = ({ account, access }: AccountDraft): boolean => !account.id.startsWith("@") && isChosen(access);
export const accountChanges = (draft: AccountDraft): AccountsChange[] => {
  const { origin, account, password, access } = draft;
  if (origin) return isSame(origin, account) ? [] : [{ is: "update", account }];
  return [{ is: "add", account, ...(choosesPassword(draft) && password ? { password } : {}) }, ...firstGrants(access, { is: "user", name: account.id }).map(grant => ({ is: "give" as const, grant }))];
};

/** @property access when it only has what it is given */
export type TokenDraft = { user: string; origin: Token | undefined; token: Token; access: FirstAccess };
export const tokenDraft = (user: string, token?: Token): TokenDraft => ({ user, origin: token, token: token ?? { name: "", isUnrestricted: false, end: undefined, comment: "" }, access: { level: undefined, machines: undefined } });
export function tokenFlaw({ user, origin, token: { name } }: TokenDraft, { users }: Accounts): string | undefined {
  if (origin || !name) return undefined;
  if (users.find(({ id }) => id === user)?.tokens.some(token => token.name === name)) return "Ce jeton existe déjà";
  if (!/^[a-z][\w.-]*$/i.test(name)) return "Une lettre sans accent, puis des lettres, des chiffres et des tirets";
  return name.length < 2 ? "Deux caractères au moins" : `${user}!${name}`.length > 64 ? "Trop long" : undefined;
}
/** Whether what it may do has to be chosen here: it would have nothing otherwise. */
export const needsAccess = ({ user, origin, token }: TokenDraft, { grants }: Accounts): boolean => !token.isUnrestricted && (!origin || (origin.isUnrestricted && !grants.some(({ holder }) => isSameHolder(holder, tokenHolder(user, token)))));
export const tokenGrants = ({ user, token, access }: TokenDraft): Grant[] => (token.isUnrestricted ? [] : firstGrants(access, tokenHolder(user, token)));
/** The accounts with it, and with what it is given. */
export function withToken(draft: TokenDraft, accounts: Accounts): Accounts {
  const { user, token } = draft, account = accounts.users.find(({ id }) => id === user);
  if (!account) return accounts;
  return tokenGrants(draft).reduce((accounts, grant) => applied(accounts, { is: "give", grant }), applied(accounts, { is: "update", account: { ...account, tokens: [...account.tokens.filter(({ name }) => name !== token.name), token] } }));
}
/** Of one that exists: a new one is made by the desk, for its secret. Its rights come first, so that there is no moment without any. */
export const tokenChanges = (draft: TokenDraft): AccountsChange[] => {
  const { origin, token, user } = draft, grants = tokenGrants(draft);
  return !origin || (isSame(origin, token) && !grants.length) ? [] : [...grants.map(grant => ({ is: "give" as const, grant })), { is: "updateToken", token, user }];
};

/** @property holder chosen first */
export type GrantDraft = { origin: Grant | undefined; holder: Holder | undefined; path: string; role: string | undefined; reachesBelow: boolean };
export const grantDraft = (holder?: Holder): GrantDraft => ({ origin: undefined, holder, path: "/vms", role: undefined, reachesBelow: true });
export const draftOfGrant = (grant: Grant): GrantDraft => ({ origin: grant, ...grant });
/** The new one is given before the old one is taken back, so that there is no moment without either. */
export function grantChanges({ origin, holder, path, role, reachesBelow }: GrantDraft): AccountsChange[] {
  if (!holder || !role) return [];
  const grant = { path, holder, role, reachesBelow: reachesBelow || !hasContents(path) }, give: AccountsChange = { is: "give", grant };
  if (!origin) return [give];
  return isSameGrant(grant, origin) ? (grant.reachesBelow === origin.reachesBelow ? [] : [give]) : [give, { is: "revoke", grant: origin }];
}
/** What it will stand in for there: of all that comes from above, the nearest. */
export const hiddenBy = ({ origin, holder, path }: GrantDraft, { grants }: Accounts): Grant | undefined =>
  wayUp(path).slice(1).flatMap(step => grants.filter(grant => grant.path === step && holder && isSameHolder(grant.holder, holder) && grant.reachesBelow && !(origin && grantKey(grant) === grantKey(origin))))[0];

/** @property members `camille@pve` */
export type GroupDraft = { origin: Group | undefined; group: Group; members: string[] };
/** Who is in it is written on each account: only those that come or go change. */
export const groupChanges = ({ origin, group, members }: GroupDraft, { users }: Accounts): AccountsChange[] => [
  ...(!origin ? [{ is: "addGroup" as const, group }] : isSame(origin, group) ? [] : [{ is: "updateGroup" as const, group }]),
  ...users.filter(({ id, groups }) => groups.includes(group.name) !== members.includes(id)).map(account => ({ is: "update" as const, account: { ...account, groups: members.includes(account.id) ? [...account.groups, group.name] : account.groups.filter(name => name !== group.name) } })),
];

export type PoolDraft = { origin: Pool | undefined; pool: Pool };
/** One pool can be in another, `lab/web`, on three levels at most. */
export function poolFlaw({ origin, pool: { id } }: PoolDraft, pools: Pool[]): string | undefined {
  const levels = id.split("/"), parent = levels.slice(0, -1).join("/");
  if (origin) return undefined;
  if (levels.length > 1) {
    if (!levels.at(-1)) return "Il manque un nom après «\u00A0/\u00A0»";
    if (levels.length > 3) return "Trois niveaux au plus";
    if (!pools.some(pool => pool.id === parent)) return `Le pool ${parent} n’existe pas`;
  }
  return nameFlaw(id, pools.map(({ id }) => id), "/");
}

/** @property privileges `VM.Audit` */
export type RoleDraft = { origin: Role | undefined; name: string; privileges: string[] };
export const roleFlaw = ({ origin, name }: RoleDraft, roles: Role[]): string | undefined => (origin ? undefined : /^pve/i.test(name) ? "PVE est réservé aux rôles de Proxmox" : nameFlaw(name, roles.map(({ name }) => name)));
export const roleChange = ({ origin, name, privileges }: RoleDraft): AccountsChange => ({ is: origin ? "updateRole" : "addRole", role: { name, privileges: privileges.toSorted(), isBuiltIn: false } });

/** @property secret the password of the reader, or the secret of the client. Never read again @property isTried Proxmox enters the directory before it writes anything */
export type RealmDraft = { origin: RealmDefinition | undefined; realm: RealmDefinition; secret: string; isTried: boolean };
/** The name or the address of a server. */
export const serverFlaw = (text: string): string | undefined => (/[^\x21-\x7e]|[/@]/.test(text) || (text.includes(":") && !text.includes("::")) ? "Un nom ou une adresse, sans port ni «\u00A0ldap://\u00A0»" : undefined);
export const issuerFlaw = (text: string): string | undefined => (!text || (/^https?:$/.test(URL.parse(text)?.protocol ?? "") && URL.parse(text)!.hostname) ? undefined : "Une adresse complète, comme https://id.example.com");
export function realmFlaw({ origin, realm: { id } }: RealmDraft, realms: RealmDefinition[]): string | undefined {
  if (origin || !id) return undefined;
  return !/^[a-z]/i.test(id) ? "Une lettre d’abord" : id.length === 1 ? "Deux caractères au moins" : id.length > 32 ? "32 caractères au plus" : nameFlaw(id, realms.map(({ id }) => id));
}
export const isRealmReady = ({ origin, realm, secret }: RealmDraft): boolean =>
  !!realm.id && (realm.kind === "ldap" ? !!(realm.server && realm.base && realm.nameAttribute) : realm.kind === "ad" ? !!(realm.server && realm.domain) : realm.kind === "openid" && !!(realm.issuer && realm.clientID)) && (!isSame(origin, realm) || !!secret);

/** @property seed the same when it is opened again: the application may have it already */
export type FactorDraft = { user: string; kind: "codes" | "recovery"; seed: string; name: string; code: string };
export const factorDraft = (user: string): FactorDraft => ({ user, kind: "codes", seed: newSeed(), name: "Téléphone", code: "" });
/** Six digits, with or without a blank in the middle. */
export const codeFlaw = ({ code }: FactorDraft): string | undefined => { const digits = code.replace(/\s/g, ""); return !digits || /^\d{6}$/.test(digits) ? undefined : "Six chiffres"; };
