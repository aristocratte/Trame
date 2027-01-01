import * as v from "valibot";
import type { Parameters } from "../../bridge.ts";
import { type Link, Unread } from "../servers/link.ts";
import type { Machine } from "./cluster.ts";
import { flag, number, text } from "./loose.ts";
import type { Pool } from "./pools.ts";

/** Somebody a role is given to. @property name `root@pam`, `famille`, `root@pam!trame` */
export type Holder = { is: "user" | "group" | "token"; name: string };
/** Another object may stand for the same one. */
export const keyOf = ({ is, name }: Holder): string => `${is} ${name}`;
export const isSameHolder = (a: Holder, b: Holder): boolean => a.is === b.is && a.name === b.name;
/** The account it is, or belongs to: `root@pam` for `root@pam!trame`. Nothing for a group. */
export const accountOf = ({ is, name }: Holder): string | undefined => (is === "user" ? name : is === "group" ? undefined : name.slice(0, name.lastIndexOf("!")));

/** The account every Proxmox has. It can do everything, whatever is written. */
export const root = "root@pam";
export const administrator: Holder = { is: "user", name: root };

/** A role somebody has on something. @property path what it is about: `/vms/110`, or something above it, `/vms`, `/`, `/pool/lab` @property reachesBelow also holds for everything under the path */
export type Grant = { path: string; holder: Holder; role: string; reachesBelow: boolean };
export const grantKey = ({ path, holder, role }: Grant): string => `${path} ${keyOf(holder)} ${role}`;
export const isSameGrant = (a: Grant, b: Grant): boolean => grantKey(a) === grantKey(b);

/** @property privileges `VM.Audit`, `VM.Console`… @property isBuiltIn comes with Proxmox, which lets nobody change it */
export type Role = { name: string; privileges: string[]; isBuiltIn: boolean };

/** What a program enters with, in the name of an account. Its secret is only known when it is made. @property name `sauvegarde`, in `root@pam!sauvegarde` @property isUnrestricted it can do all that its account can. Otherwise only what it has been granted itself, as long as its account can do it too. @property end in seconds, nothing when it has none */
export type Token = { name: string; isUnrestricted: boolean; end: number | undefined; comment: string };
export const tokenHolder = (user: string, { name }: Pick<Token, "name">): Holder => ({ is: "token", name: `${user}!${name}` });

/** Somebody who can enter a server, with the programs that do it in his name. @property id `camille@pve` */
export type Account = { id: string; isOn: boolean; end: number | undefined; firstName: string; lastName: string; mail: string; comment: string; groups: string[]; tokens: Token[] };
export const newAccount = (id = ""): Account => ({ id, isOn: true, end: undefined, firstName: "", lastName: "", mail: "", comment: "", groups: [], tokens: [] });

/** Who is in it is written on each account. */
export type Group = { name: string; comment: string };

/** Everybody who can enter a server, and all that has been granted there. `root@pam` is never among the grants: he can do everything anyway. */
export type Accounts = { users: Account[]; groups: Group[]; roles: Role[]; grants: Grant[] };

const inOrder = (a: string, b: string) => a.localeCompare(b, "fr", { numeric: true });
const byHolder = (a: Grant, b: Grant) => inOrder(a.holder.name, b.holder.name) || inOrder(a.role, b.role);
/** In an order of their own, `root@pam` first: Proxmox gives them in another one each time. */
const sorted = ({ users, groups, roles, grants }: Accounts): Accounts => ({
  users: users.toSorted((a, b) => Number(b.id === root) - Number(a.id === root) || inOrder(a.id, b.id)), groups: groups.toSorted((a, b) => inOrder(a.name, b.name)),
  roles: roles.toSorted((a, b) => inOrder(a.name, b.name)), grants: grants.toSorted((a, b) => inOrder(a.path, b.path) || byHolder(a, b)),
});

const maybe = v.nullish(text, "");
/** `0` for what never ends. */
const End = v.pipe(v.nullish(number, 0), v.transform(seconds => seconds || undefined));
const Tokens = v.array(v.object({ tokenid: text, privsep: v.nullish(flag, true), expire: End, comment: maybe }));
const Users = v.array(v.object({ userid: text, enable: v.nullish(flag, true), expire: End, firstname: maybe, lastname: maybe, email: maybe, comment: maybe, groups: maybe, tokens: v.nullish(Tokens, []) }));
const Rights = v.record(v.string(), v.record(v.string(), v.unknown()));
const Grants = v.array(v.object({ path: text, type: v.picklist(["user", "group", "token"]), ugid: text, roleid: text, propagate: v.nullish(flag, true) }));
const Roles = v.array(v.object({ roleid: text, privs: maybe, special: v.nullish(flag, false) }));
const listed = (words: string) => words.split(",").filter(Boolean);

const readingUsers = (link: Link, filter: Parameters = {}): Promise<Account[]> =>
  link.get(["access", "users"], answer => v.parse(Users, answer).map(({ userid, enable, expire, firstname, lastname, email, comment, groups, tokens }) => ({
    id: userid, isOn: enable, end: expire, firstName: firstname, lastName: lastname, mail: email, comment, groups: listed(groups),
    // A blank stands for no comment, see `tokenParameters`.
    tokens: tokens.map(({ tokenid, privsep, expire, comment }) => ({ name: tokenid, isUnrestricted: !privsep, end: expire, comment: comment.trim() })),
  })), { ...filter, full: "1" });
const readingGroups = (link: Link): Promise<Group[]> => link.get(["access", "groups"], answer => v.parse(v.array(v.object({ groupid: text, comment: maybe })), answer).map(({ groupid, comment }) => ({ name: groupid, comment })));
const readingRoles = (link: Link): Promise<Role[]> => link.get(["access", "roles"], answer => v.parse(Roles, answer).map(({ roleid, privs, special }) => ({ name: roleid, privileges: listed(privs).sort(), isBuiltIn: special })));

/** All that has been granted on the server. */
async function readingGrants(link: Link): Promise<Grant[]> {
  // Proxmox leaves out what the account may not see without a word, and « nobody has access » would be a lie.
  const rights = await link.get(["access", "permissions"], answer => v.parse(Rights, answer));
  if (!Number(rights["/"]?.["Permissions.Modify"] ?? 0) && rights["/access"]?.["Sys.Audit"] === undefined) throw new Unread({ kind: "forbidden", message: "Permission check failed (/access, Sys.Audit)" });
  return link.get(["access", "acl"], answer => v.parse(Grants, answer).map(({ path, type, ugid, roleid, propagate }) => ({ path, holder: { is: type, name: ugid }, role: roleid, reachesBelow: propagate })));
}

export async function readingAccounts(link: Link): Promise<Accounts> {
  // First: an account that may not see them would find a server where nobody can do anything.
  const grants = await readingGrants(link), [users, groups, roles] = await Promise.all([readingUsers(link), readingGroups(link), readingRoles(link)]);
  return sorted({ users, groups, roles, grants });
}
/** Only those who can sign in, without what they are granted. An account that manages nobody only finds itself there. */
export async function readingDirectory(link: Link): Promise<Accounts> {
  const [users, groups, roles] = await Promise.all([readingUsers(link, { enabled: "1" }), readingGroups(link), readingRoles(link)]);
  return sorted({ users, groups, roles, grants: [] });
}
/** Everybody a role can be given to: users, each followed by its tokens, then groups. */
export const holdersIn = ({ users, groups }: Accounts): Holder[] => [...users.flatMap(({ id, tokens }) => [{ is: "user" as const, name: id }, ...tokens.toSorted((a, b) => inOrder(a.name, b.name)).map(token => tokenHolder(id, token))]), ...groups.map(({ name }) => ({ is: "group" as const, name }))];

export const machinePath = ({ id }: Pick<Machine, "id">): string => `/vms/${id}`;
/** `/vms/109`, `/vms`, `/` */
export const wayUp = (path: string): string[] => {
  const steps = path.split("/").filter(Boolean);
  return Array.from({ length: steps.length + 1 }, (_, index) => `/${steps.slice(0, steps.length - index).join("/")}`);
};
/** Rights come down to a machine by two ways, its place among the machines and its pool. On each, what a holder has nearest to the machine replaces what the same holder has further up. */
export function reaching(grants: Grant[], machine: Pick<Machine, "id">, pool: string | undefined): Grant[] {
  const found: Grant[] = [];
  for (const end of [machinePath(machine), ...(pool ? [`/pool/${pool}`] : [])]) {
    const settled = new Set<string>();
    for (const path of wayUp(end)) {
      const here = grants.filter(grant => grant.path === path && (grant.reachesBelow || path === end) && !settled.has(keyOf(grant.holder)));
      for (const { holder } of here) settled.add(keyOf(holder));
      found.push(...here.toSorted(byHolder).filter(grant => !found.some(other => isSameGrant(grant, other))));
    }
  }
  return found;
}
/** The machine's own, then those it gets from above. */
export async function grantsOn(link: Link, machine: Machine): Promise<Grant[]> {
  const grants = await readingGrants(link), pool = await link.get(["cluster", "resources"], answer => v.parse(v.array(v.object({ vmid: v.nullish(number), pool: v.nullish(text) })), answer).find(({ vmid }) => vmid === machine.id)?.pool, { type: "vm" });
  return reaching(grants, machine, pool ?? undefined);
}

/** One thing to change in who can enter a server, or in what they can do there. */
export type AccountsChange =
  /** @property password what he will type to enter, when Proxmox is the one that keeps it: sent once, and kept nowhere */
  | { is: "add"; account: Account; password?: string }
  | { is: "update"; account: Account }
  | { is: "remove"; user: string }
  | { is: "updateToken"; token: Token; user: string }
  /** Whoever enters with it is out. It is also what a new secret does to those who have the old one. */
  | { is: "removeToken"; name: string; user: string }
  | { is: "addGroup" | "updateGroup"; group: Group }
  | { is: "addRole" | "updateRole"; role: Role }
  | { is: "removeGroup" | "removeRole"; name: string }
  /** Replaces, there and below, whatever the holder gets from above. */
  | { is: "give" | "revoke"; grant: Grant };

/** What a change makes of them, the way Proxmox does it: what is granted goes with whom, or with what, it is about. */
export function applied(accounts: Accounts, change: AccountsChange): Accounts {
  const { users, groups, roles, grants } = accounts, withUser = (id: string, edit: (account: Account) => Account) => users.map(account => (account.id === id ? edit(account) : account));
  const without = (isGone: (grant: Grant) => boolean) => grants.filter(grant => !isGone(grant));
  const next = ((): Partial<Accounts> => {
    switch (change.is) {
      case "add": return { users: [...users, change.account] };
      case "update": return { users: withUser(change.account.id, () => change.account) };
      case "remove": return { users: users.filter(({ id }) => id !== change.user), grants: without(({ holder }) => accountOf(holder) === change.user) };
      case "updateToken": return { users: withUser(change.user, account => ({ ...account, tokens: account.tokens.map(token => (token.name === change.token.name ? change.token : token)) })) };
      case "removeToken": return { users: withUser(change.user, account => ({ ...account, tokens: account.tokens.filter(({ name }) => name !== change.name) })), grants: without(({ holder }) => isSameHolder(holder, tokenHolder(change.user, change))) };
      case "addGroup": return { groups: [...groups, change.group] };
      case "updateGroup": return { groups: groups.map(group => (group.name === change.group.name ? change.group : group)) };
      case "removeGroup": return { groups: groups.filter(({ name }) => name !== change.name), users: users.map(account => ({ ...account, groups: account.groups.filter(name => name !== change.name) })), grants: without(({ holder }) => holder.is === "group" && holder.name === change.name) };
      case "addRole": return { roles: [...roles, change.role] };
      case "updateRole": return { roles: roles.map(role => (role.name === change.role.name ? change.role : role)) };
      case "removeRole": return { roles: roles.filter(({ name }) => name !== change.name), grants: without(({ role }) => role === change.name) };
      // To root, Proxmox says yes, and writes nothing: he can do everything as it is.
      case "give": return { grants: [...without(grant => isSameGrant(grant, change.grant)), ...(isSameHolder(change.grant.holder, administrator) ? [] : [change.grant])] };
      case "revoke": return { grants: without(grant => isSameGrant(grant, change.grant)) };
    }
  })();
  return sorted({ ...accounts, ...next });
}

const ending = (end: number | undefined) => String(end ?? 0);
/** All of them: one that is left out would stay as it was. */
const accountParameters = ({ isOn, end, firstName, lastName, mail, comment, groups }: Account): Parameters => ({ enable: isOn ? "1" : "0", expire: ending(end), firstname: firstName, lastname: lastName, email: mail, comment, groups: groups.toSorted().join(",") });
/** Proxmox takes an empty comment for nothing to change. A blank does take the place of the old one. */
const tokenParameters = ({ isUnrestricted, end, comment }: Token): Parameters => ({ privsep: isUnrestricted ? "0" : "1", expire: ending(end), comment: comment || " " });
const grantParameters = ({ path, role, holder }: Grant): Parameters => ({ path, roles: role, [`${holder.is}s`]: holder.name });

export async function changeAccounts(link: Link, change: AccountsChange): Promise<void> {
  switch (change.is) {
    case "add": return void (await link.send("POST", ["access", "users"], { ...accountParameters(change.account), userid: change.account.id, ...(change.password ? { password: change.password } : {}) }));
    case "update": return void (await link.send("PUT", ["access", "users", change.account.id], accountParameters(change.account)));
    case "remove": return void (await link.send("DELETE", ["access", "users", change.user]));
    case "updateToken": return void (await link.send("PUT", ["access", "users", change.user, "token", change.token.name], tokenParameters(change.token)));
    case "removeToken": return void (await link.send("DELETE", ["access", "users", change.user, "token", change.name]));
    case "addGroup": return void (await link.send("POST", ["access", "groups"], { groupid: change.group.name, comment: change.group.comment }));
    case "updateGroup": return void (await link.send("PUT", ["access", "groups", change.group.name], { comment: change.group.comment }));
    case "removeGroup": return void (await link.send("DELETE", ["access", "groups", change.name]));
    case "addRole": return void (await link.send("POST", ["access", "roles"], { roleid: change.role.name, privs: change.role.privileges.join(",") }));
    case "updateRole": return void (await link.send("PUT", ["access", "roles", change.role.name], { privs: change.role.privileges.join(",") }));
    case "removeRole": return void (await link.send("DELETE", ["access", "roles", change.name]));
    case "give": return void (await link.send("PUT", ["access", "acl"], { ...grantParameters(change.grant), ...(change.grant.reachesBelow ? {} : { propagate: "0" }) }));
    case "revoke": return void (await link.send("PUT", ["access", "acl"], { ...grantParameters(change.grant), delete: "1" }));
  }
}

/** What Proxmox takes for a password. */
export const passwordLengths = { least: 8, most: 64 };
/** Of an account that Proxmox, or the Linux under it, keeps itself. */
export const setPassword = async (link: Link, user: string, password: string): Promise<void> => void (await link.send("PUT", ["access", "password"], { userid: user, password }));

/** @property id `root@pam!sauvegarde` */
export type Secret = { id: string; secret: string };
const readSecret = (answer: unknown): Secret => {
  const read = v.safeParse(v.object({ "full-tokenid": text, value: text }), answer);
  if (!read.success) throw new Unread({ kind: "rejected", message: "Proxmox n’a pas donné le secret du jeton" });
  return { id: read.output["full-tokenid"], secret: read.output.value };
};
/** The only time its secret is told. */
export const createToken = async (link: Link, user: string, token: Token): Promise<Secret> => readSecret(await link.send("POST", ["access", "users", user, "token", token.name], tokenParameters(token)));
/**
 * Another secret for the same token: whoever has the old one is out. What it may do stays.
 * @param grants its own. A server that cannot do it in one go makes another token of the same name, and gives them again.
 * @returns what could not be given again, too: the secret is there all the same, and is not told twice
 */
export async function renewToken(link: Link, user: string, token: Token, grants: Grant[]): Promise<{ secret: Secret; lost: Grant[] }> {
  try {
    return { secret: readSecret(await link.send("PUT", ["access", "users", user, "token", token.name], { regenerate: "1" })), lost: [] };
  } catch (error) {
    // Before 9.1. Nothing has been done yet.
    if (!(error instanceof Unread) || !error.message.includes("regenerate")) throw error;
  }
  await changeAccounts(link, { is: "removeToken", name: token.name, user });
  const secret = await createToken(link, user, token), lost: Grant[] = [];
  for (const grant of grants) await changeAccounts(link, { is: "give", grant }).catch(() => lost.push(grant));
  return { secret, lost };
}

const groupsOf = ({ users }: Accounts, holder: Holder): Set<string> => new Set(holder.is === "user" ? users.find(({ id }) => id === holder.name)?.groups.map(name => keyOf({ is: "group", name })) : []);
const findToken = ({ users }: Accounts, holder: Holder): { account: Account; token: Token } | undefined => {
  if (holder.is !== "token") return undefined;
  for (const account of users) for (const token of account.tokens) if (isSameHolder(tokenHolder(account.id, token), holder)) return { account, token };
  return undefined;
};
/** What is written that counts for somebody: on one path, what is given to him replaces what his groups give. A token without restrictions has what its account has. */
export function grantsFor(accounts: Accounts, holder: Holder): Grant[] {
  const found = findToken(accounts, holder);
  if (found?.token.isUnrestricted) return grantsFor(accounts, { is: "user", name: found.account.id });
  const groups = groupsOf(accounts, holder), own = new Set(accounts.grants.filter(grant => isSameHolder(grant.holder, holder)).map(({ path }) => path));
  return accounts.grants.filter(grant => isSameHolder(grant.holder, holder) || (groups.has(keyOf(grant.holder)) && !own.has(grant.path)));
}
/** Of all that is written on the way to a path, what is nearest to it. A role that is not there any more counts for nothing. */
function nearestRoles(accounts: Accounts, holder: Holder, path: string): string[] {
  const groups = groupsOf(accounts, holder);
  for (const step of wayUp(path)) {
    const here = accounts.grants.filter(grant => grant.path === step && (grant.reachesBelow || step === path) && (isSameHolder(grant.holder, holder) || groups.has(keyOf(grant.holder)))), own = here.filter(grant => isSameHolder(grant.holder, holder));
    if (here.length) return (own.length ? own : here).map(({ role }) => role);
  }
  return [];
}
function granted(accounts: Accounts, holder: Holder, path: string, pools: Pool[]): Set<string> {
  const homes = pools.filter(({ machines, storages }) => machines.some(id => path === `/vms/${id}`) || storages.some(name => path === `/storage/${name}`)), given = new Set([path, ...homes.map(({ id }) => `/pool/${id}`)].flatMap(place => nearestRoles(accounts, holder, place)));
  // This one takes away what the others give, wherever it comes from.
  return new Set(given.has("NoAccess") ? [] : accounts.roles.filter(({ name }) => given.has(name)).flatMap(({ privileges }) => privileges));
}
/** All that somebody can do somewhere, worked out the way Proxmox does. @param pools what is granted on one holds for the machines and the storages in it */
export function privilegesOf(accounts: Accounts, holder: Holder, path: string, pools: Pool[] = []): Set<string> {
  if (isSameHolder(holder, administrator)) return new Set(accounts.roles.flatMap(({ privileges }) => privileges));
  if (holder.is !== "token") return granted(accounts, holder, path, pools);
  const found = findToken(accounts, holder);
  if (!found) return new Set();
  // Never more than its account.
  const most = privilegesOf(accounts, { is: "user", name: found.account.id }, path, pools);
  return found.token.isUnrestricted ? most : most.intersection(granted(accounts, holder, path, pools));
}
/** Whether he can change what anybody may do, himself included: nothing is out of his reach. */
export const isAdministrator = (accounts: Accounts, holder: Holder): boolean => privilegesOf(accounts, holder, "/").has("Permissions.Modify");

/**
 * Why something cannot be changed from here: somebody would be out, with nobody left to let him in again.
 *
 * `ownToken`: what the app itself enters with would stop working. `ownAccount`: the account it enters for would. `ownRights`: it would still enter, and could no longer change anything.
 * `lastAdministrator`: nobody could change anything any more. `root`: Proxmox needs him, and makes him again without his second factor when he is deleted.
 */
export type Lockout = "ownToken" | "ownAccount" | "ownRights" | "lastAdministrator" | "root";

/** Until when somebody can enter. */
function endOf(accounts: Accounts, holder: Holder): number {
  const account = accounts.users.find(({ id }) => id === accountOf(holder));
  if (!account?.isOn) return 0;
  const end = account.end ?? Number.POSITIVE_INFINITY, found = findToken(accounts, holder);
  return holder.is !== "token" ? end : found ? Math.min(end, found.token.end ?? Number.POSITIVE_INFINITY) : 0;
}
/** How long somebody can still enter and change everything. */
const lastAdministration = (accounts: Accounts) => Math.max(0, ...accounts.users.map(({ id }): Holder => ({ is: "user", name: id })).filter(holder => isAdministrator(accounts, holder)).map(holder => endOf(accounts, holder)));
/** Who would be out if all of these were done. @param own what the app itself enters with */
export function lockoutBy(accounts: Accounts, changes: AccountsChange[], own: Holder | undefined, now = Date.now() / 1000): Lockout | undefined {
  if (changes.some(change => change.is === "remove" && change.user === root)) return "root";
  const after = changes.reduce(applied, accounts);
  if (own && endOf(accounts, own) > now) {
    if (endOf(after, own) < endOf(accounts, own)) {
      const account: Holder = { is: "user", name: accountOf(own) ?? own.name };
      return endOf(after, account) < endOf(accounts, account) ? "ownAccount" : "ownToken";
    }
    if (isAdministrator(accounts, own) && !isAdministrator(after, own)) return "ownRights";
  }
  return lastAdministration(accounts) > now && lastAdministration(after) < lastAdministration(accounts) ? "lastAdministrator" : undefined;
}
