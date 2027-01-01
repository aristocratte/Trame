import * as v from "valibot";
import type { Parameters } from "../../bridge.ts";
import type { Link } from "../servers/link.ts";
import type { Holder } from "./accounts.ts";
import { taskIn } from "./calls.ts";
import { Fields } from "./configuration/fields.ts";
import { flag, number, text } from "./loose.ts";

const kinds = [/** The accounts of the Linux under Proxmox. */ "pam", /** Those Proxmox keeps itself. */ "pve", "ldap", "ad", "openid"] as const;
/** `other` is read, and left alone. */
export type RealmKind = (typeof kinds)[number] | "other";
/** Always there, with nothing to set but their words. They are also those that keep a password that can be chosen from here. */
export const isBuiltIn = (kind: RealmKind): boolean => kind === "pam" || kind === "pve";
export const isDirectory = (kind: RealmKind): boolean => kind === "ldap" || kind === "ad";

/** What goes from here when it is no longer in the directory: the account or the group itself, its names, addresses and comments, what had been granted to it. */
export const removals = ["entry", "properties", "acl"] as const;
export type Removal = (typeof removals)[number];
/** What Proxmox takes from a directory, and what it does with it. Empty texts leave it to what it usually looks for. */
export type RealmSync = {
  scope: "both" | "users" | "groups";
  /** Somebody new can enter at once. */
  enablesNew: boolean;
  removals: Removal[];
  /** `(objectClass=person)` */
  userFilter: string;
  groupFilter: string;
  /** Where groups are, when it is not where people are. */
  groupBase: string;
  /** `inetorgperson, posixaccount` */
  userClasses: string;
  groupClasses: string;
  /** What names a group: `cn`. */
  groupNameAttribute: string;
  /** Which attribute of the directory fills what: `email=mail,firstname=givenName`. */
  attributes: string;
};
/** Where accounts are kept, and how Proxmox makes sure of who enters. */
export type RealmDefinition = {
  /** `maison`, in `camille@maison` */
  id: string;
  kind: RealmKind;
  comment: string;
  /** Offered first when somebody signs in. There is one at most. */
  isDefault: boolean;
  // Of a directory.
  server: string;
  fallbackServer: string;
  port: number | null;
  encryption: "ldap" | "ldaps" | "ldap+starttls";
  /** Whether its certificate has to be a good one. */
  checksCertificate: boolean;
  /** Where people are: `ou=people,dc=maison,dc=lan`. */
  base: string;
  /** What people type as their name: `uid`. */
  nameAttribute: string;
  /** Of Active Directory: `maison.lan`. */
  domain: string;
  /** What Proxmox reads the directory with. Empty: as anybody. */
  reader: string;
  sync: RealmSync;
  // Of a sign-in page that speaks OpenID Connect.
  issuer: string;
  clientID: string;
  /** What makes the name of the account: `username`, `email`. Chosen once and for all. */
  nameClaim: string;
  /** Whoever comes gets an account, without any right. */
  createsAccounts: boolean;
  scopes: string;
  /** Of all the realms, as they were read: Proxmox refuses a change made over somebody else's. */
  digest: string | undefined;
};
export const newRealm = (kind: RealmKind): RealmDefinition => ({
  id: "", kind, comment: "", isDefault: false, server: "", fallbackServer: "", port: null, encryption: isDirectory(kind) ? "ldaps" : "ldap", checksCertificate: false, base: "", nameAttribute: kind === "ldap" ? "uid" : "", domain: "", reader: "",
  sync: { scope: "both", enablesNew: true, removals: [], userFilter: "", groupFilter: "", groupBase: "", userClasses: "", groupClasses: "", groupNameAttribute: "", attributes: "" },
  // Whoever comes for the first time could not enter otherwise.
  issuer: "", clientID: "", nameClaim: kind === "openid" ? "username" : "", createsAccounts: kind === "openid", scopes: "", digest: undefined,
});

const maybe = v.nullish(text, "");
const Entry = v.object({
  type: text, comment: maybe, default: v.nullish(flag, false), digest: v.nullish(text), server1: maybe, server2: maybe, port: v.nullish(number, null), mode: maybe, secure: v.nullish(flag, false), verify: v.nullish(flag, false), base_dn: maybe, user_attr: maybe, domain: maybe, bind_dn: maybe,
  "sync-defaults-options": maybe, filter: maybe, group_filter: maybe, group_dn: maybe, user_classes: maybe, group_classes: maybe, group_name_attr: maybe, sync_attributes: maybe, "issuer-url": maybe, "client-id": maybe, "username-claim": maybe, autocreate: v.nullish(flag, false), scopes: maybe,
});
function readRealm(id: string, answer: unknown): RealmDefinition {
  const entry = v.parse(Entry, answer), usual = Fields.read(entry["sync-defaults-options"]), gone = (usual.get("remove-vanished") ?? "").split(";"), { mode } = entry;
  return {
    id, kind: kinds.find(kind => kind === entry.type) ?? "other", comment: entry.comment, isDefault: entry.default, server: entry.server1, fallbackServer: entry.server2, port: entry.port,
    // The second is the older way to say it.
    encryption: mode === "ldaps" || mode === "ldap+starttls" || mode === "ldap" ? mode : entry.secure ? "ldaps" : "ldap",
    checksCertificate: entry.verify, base: entry.base_dn, nameAttribute: entry.user_attr, domain: entry.domain, reader: entry.bind_dn, issuer: entry["issuer-url"], clientID: entry["client-id"], nameClaim: entry["username-claim"], createsAccounts: entry.autocreate, scopes: entry.scopes, digest: entry.digest ?? undefined,
    sync: {
      scope: (["users", "groups"] as const).find(scope => scope === usual.get("scope")) ?? "both", enablesNew: usual.get("enable-new") !== "0", removals: removals.filter(name => gone.includes(name)), userFilter: entry.filter, groupFilter: entry.group_filter, groupBase: entry.group_dn,
      userClasses: entry.user_classes, groupClasses: entry.group_classes, groupNameAttribute: entry.group_name_attr, attributes: entry.sync_attributes,
    },
  };
}
/** The two that are always there first. */
export async function readingRealms(link: Link): Promise<RealmDefinition[]> {
  const names = await link.get(["access", "domains"], answer => v.parse(v.array(v.object({ realm: text })), answer).map(({ realm }) => realm));
  const realms = await Promise.all(names.map(name => link.get(["access", "domains", name], answer => readRealm(name, answer))));
  return realms.sort((a, b) => Number(isBuiltIn(b.kind)) - Number(isBuiltIn(a.kind)) || a.id.localeCompare(b.id, "fr"));
}

const spelledRemovals = (names: readonly Removal[]) => names.toSorted().join(";") || "none";
/** Those that say something, by the names of Proxmox. The secret is never among them. */
export function realmOptions(realm: RealmDefinition): Parameters {
  const { kind, sync } = realm;
  const all: Record<string, string> = {
    comment: realm.comment, default: realm.isDefault ? "1" : "",
    ...(isDirectory(kind) ? {
      server1: realm.server, server2: realm.fallbackServer, mode: realm.encryption === "ldap" ? "" : realm.encryption, base_dn: realm.base, user_attr: realm.nameAttribute, bind_dn: realm.reader, port: realm.port === null ? "" : String(realm.port), verify: realm.checksCertificate ? "1" : "",
      domain: kind === "ad" ? realm.domain : "", "sync-defaults-options": `scope=${sync.scope},enable-new=${sync.enablesNew ? 1 : 0},remove-vanished=${spelledRemovals(sync.removals)}`, filter: sync.userFilter, group_filter: sync.groupFilter, group_dn: sync.groupBase, user_classes: sync.userClasses,
      group_classes: sync.groupClasses, group_name_attr: sync.groupNameAttribute, sync_attributes: sync.attributes,
    } : {}),
    ...(kind === "openid" ? { "issuer-url": realm.issuer, "client-id": realm.clientID, scopes: realm.scopes, autocreate: realm.createsAccounts ? "1" : "" } : {}),
  };
  return Object.fromEntries(Object.entries(all).filter(([, value]) => value));
}
/** @property secret what goes with the reader, or with the client. Empty to leave the one there is @property isTried Proxmox enters the directory with it first, and keeps nothing when it cannot */
export type Entering = { secret: string; isTried: boolean };
const entering = ({ kind }: RealmDefinition, { secret, isTried }: Entering): Parameters => ({ ...(secret ? { [kind === "openid" ? "client-key" : "password"]: secret } : {}), ...(isDirectory(kind) && isTried ? { "check-connection": "1" } : {}) });
export const addRealm = async (link: Link, realm: RealmDefinition, way: Entering): Promise<void> => void (await link.send("POST", ["access", "domains"], { realm: realm.id, type: realm.kind, ...realmOptions(realm), ...entering(realm, way), ...(realm.nameClaim ? { "username-claim": realm.nameClaim } : {}) }));
export async function changeRealm(link: Link, old: RealmDefinition, realm: RealmDefinition, way: Entering): Promise<void> {
  const options = realmOptions(realm), gone = Object.keys(realmOptions(old)).filter(name => !(name in options));
  await link.send("PUT", ["access", "domains", old.id], { ...options, ...entering(realm, way), ...(gone.length ? { delete: gone.sort().join(",") } : {}), ...(old.digest ? { digest: old.digest } : {}) });
}
/** Its accounts stay written, and nobody enters with them any more. */
export const removeRealm = async (link: Link, id: string): Promise<void> => void (await link.send("DELETE", ["access", "domains", id]));

/** Makes accounts and groups of those of the directory. @param isTrial writes nothing. What would be done is in the log of the task @returns the task */
export const syncRealm = async (link: Link, id: string, { scope, enablesNew, removals }: RealmSync, isTrial: boolean): Promise<string> =>
  taskIn(await link.send("POST", ["access", "domains", id, "sync"], { scope, "enable-new": enablesNew ? "1" : "0", "remove-vanished": spelledRemovals(removals), "dry-run": isTrial ? "1" : "0" }));
/** What a synchronisation has done to accounts and groups, or would do. */
export type SyncReport = { added: Holder[]; updated: Holder[]; removed: Holder[] };
/** @param log of the task: `adding user 'camille@maison'` */
export function readSyncReport(log: string[]): SyncReport {
  const lines = log.flatMap(line => line.match(/^(\w+) (user|group) '(.+)'\s*$/)?.slice(1, 4) ? [line.match(/^(\w+) (user|group) '(.+)'\s*$/)!] : []);
  const those = (...verbs: string[]) => lines.filter(([, verb]) => verbs.includes(verb!)).map(([, , is, name]): Holder => ({ is: is as "user" | "group", name: name! }));
  return { added: those("adding"), updated: those("updating", "overwriting"), removed: those("remove") };
}
