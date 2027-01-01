type User = { userid: string; enable: number; expire: number; firstname?: string; lastname?: string; email?: string; comment?: string; groups?: string; tokens: Record<string, unknown>[] };
type Entry = { path: string; type: string; ugid: string; roleid: string; propagate: number };

const machine = "VM.Audit VM.Console VM.PowerMgmt VM.Config.CDROM VM.Config.Cloudinit VM.Backup VM.GuestAgent.Audit".split(" "), settings = "VM.Config.CPU VM.Config.Memory VM.Config.Disk VM.Config.Network VM.Config.HWType VM.Config.Options VM.Snapshot VM.Snapshot.Rollback VM.Allocate VM.Clone VM.Migrate VM.Monitor VM.GuestAgent.Unrestricted".split(" ");
const rest = "Datastore.Allocate Datastore.AllocateSpace Datastore.AllocateTemplate Datastore.Audit Sys.Audit Sys.Console Sys.Modify Sys.PowerMgmt Sys.Syslog User.Modify Group.Allocate Realm.Allocate Realm.AllocateUser Pool.Allocate Pool.Audit SDN.Use SDN.Audit SDN.Allocate Mapping.Use Mapping.Audit Mapping.Modify Permissions.Modify".split(" ");

/** Proxmox answers nothing to what it has done. */
const done = (_: unknown): null => null;

type Realm = Record<string, unknown> & { realm: string; type: string };
type Factor = { id: string; type: string; description: string; created: number; enable?: number };

/** Who can enter a small server, and what they can do there. */
export class People {
  readonly #begin: (type: string, id: string, log?: string[]) => string;
  realms: Realm[] = [{ realm: "pve", type: "pve", comment: "Proxmox VE authentication server" }, { realm: "maison", type: "ldap", comment: "Annuaire", server1: "annuaire.example.org", base_dn: "ou=people,dc=example,dc=org", user_attr: "uid", mode: "ldaps", "sync-defaults-options": "scope=both,enable-new=1" }, { realm: "pam", type: "pam", comment: "Linux PAM" }];
  #factors: { userid: string; entries: Factor[]; "totp-locked"?: number }[] = [{ userid: "camille@pve", "totp-locked": 1, entries: [{ id: "totp:1", type: "totp", description: "Téléphone", created: 1_780_000_000 }, { id: "recovery", type: "recovery", description: "", created: 1_780_000_000 }] }];

  constructor(begin: (type: string, id: string, log?: string[]) => string) {
    this.#begin = begin;
  }

  #users: User[] = [
    { userid: "root@pam", enable: 1, expire: 0, email: "moi@example.org", tokens: [{ tokenid: "trame", privsep: 0, expire: 0, comment: "Trame" }, { tokenid: "sauvegarde", privsep: 1, expire: 0 }] },
    { userid: "camille@pve", enable: 1, expire: 0, firstname: "Camille", lastname: "Martin", groups: "famille", tokens: [] },
    { userid: "leo@pve", enable: 1, expire: 0, groups: "famille", tokens: [] },
    { userid: "ancien@pve", enable: 0, expire: 0, comment: "Stage d’été", tokens: [] },
  ];
  #groups = [{ groupid: "famille", comment: "Ceux de la maison" }];
  #roles: { roleid: string; privs: string; special: number }[] = [
    ["Administrator", [...machine, ...settings, ...rest]], ["NoAccess", []], ["PVEAdmin", [...machine, ...settings, ...rest].filter(name => !/^(Permissions|Sys\.(Modify|PowerMgmt)|Realm\.Allocate$)/.test(name))], ["PVEAuditor", ["VM.Audit", "VM.GuestAgent.Audit", "Datastore.Audit", "Sys.Audit", "Pool.Audit", "SDN.Audit", "Mapping.Audit"]],
    ["PVEVMAdmin", [...machine, ...settings]], ["PVEVMUser", machine], ["PVEDatastoreAdmin", rest.slice(0, 4)], ["PVEDatastoreUser", ["Datastore.AllocateSpace", "Datastore.Audit"]], ["PVETemplateUser", ["VM.Audit", "VM.Clone"]],
  ].map(([roleid, privs]) => ({ roleid: roleid as string, privs: (privs as string[]).join(","), special: 1 }));
  #grants: Entry[] = [{ path: "/vms", type: "group", ugid: "famille", roleid: "PVEAuditor", propagate: 1 }, { path: "/vms/109", type: "user", ugid: "camille@pve", roleid: "PVEVMUser", propagate: 1 }, { path: "/storage/local", type: "token", ugid: "root@pam!sauvegarde", roleid: "PVEDatastoreUser", propagate: 1 }];

  /** @param part `users/camille@pve`, without `/access` */
  answer(method: string, part: string, asked: URLSearchParams): unknown {
    const [kind, name = "", , token = ""] = part.split("/").map(decodeURIComponent), given = Object.fromEntries(asked), user = this.#users.find(({ userid }) => userid === name);
    switch (kind) {
      case "permissions": return { "/": { "Permissions.Modify": 1 } };
      case "acl": {
        if (method === "GET") return this.#grants;
        const type = (["user", "group", "token"] as const).find(type => asked.has(`${type}s`))!, ugid = asked.get(`${type}s`)!, path = asked.get("path")!, roleid = asked.get("roles")!;
        this.#grants = this.#grants.filter(grant => !(grant.path === path && grant.ugid === ugid && grant.roleid === roleid));
        if (!asked.has("delete")) this.#grants.push({ path, type, ugid, roleid, propagate: Number(asked.get("propagate") ?? 1) });
        return null;
      }
      case "tfa": {
        const own = this.#factors.find(({ userid }) => userid === name), id = part.split("/").slice(2).join("/");
        if (method === "GET") return this.#factors;
        if (method === "POST") {
          const entry: Factor = { id: asked.get("type") === "recovery" ? "recovery" : `totp:${Date.now()}`, type: asked.get("type") ?? "", description: asked.get("description") ?? "", created: Math.floor(Date.now() / 1000) };
          if (own) own.entries.push(entry); else this.#factors.push({ userid: name, entries: [entry] });
          return { id: entry.id, ...(entry.type === "recovery" ? { recovery: Array.from({ length: 10 }, (_, index) => `${index}a2b-c3d4-e5f6-7890`) } : {}) };
        }
        if (method === "PUT") return Object.assign(own!.entries.find(entry => entry.id === id)!, { enable: Number(asked.get("enable")) }) && null;
        return done((own!.entries = own!.entries.filter(entry => entry.id !== id)));
      }
      case "domains": {
        const realm = this.realms.find(({ realm }) => realm === name);
        if (method === "GET") { const { realm: _, ...facts } = realm!; return facts; }
        if (part.endsWith("/sync")) return this.#begin("auth-realm-sync", name, ["starting sync for realm maison", "got data from server, updating users and groups", "adding user 'nina@maison'", "updating user 'hugo@maison'", ...(asked.get("remove-vanished")?.includes("entry") ? ["remove user 'parti@maison'"] : []), "TASK OK"]);
        if (method === "DELETE") return done((this.realms = this.realms.filter(other => other !== realm)));
        if (!realm) return this.realms.push(given as Realm) && null;
        if (asked.has("default")) for (const other of this.realms) delete other.default;
        for (const option of asked.get("delete")?.split(",") ?? []) delete realm[option];
        return Object.assign(realm, given) && null;
      }
      case "users": {
        if (part.endsWith("/unlock-tfa")) return done(delete this.#factors.find(({ userid }) => userid === name)!["totp-locked"]);
        if (token) {
          const old = user?.tokens.find(({ tokenid }) => tokenid === token);
          if (method === "DELETE") return done((user!.tokens = user!.tokens.filter(own => own !== old)));
          if (method === "POST") user!.tokens.push({ tokenid: token, ...given });
          else Object.assign(old!, given);
          return method === "POST" || asked.has("regenerate") ? { "full-tokenid": `${name}!${token}`, value: "00000000-1111-2222-3333-444444444444" } : null;
        }
        if (method === "GET") return this.#users.filter(({ enable }) => !asked.has("enabled") || Number(enable) === 1);
        if (method === "DELETE") return done((this.#users = this.#users.filter(other => other !== user)));
        const { password: _, ...facts } = given;
        return (user ? Object.assign(user, facts) : this.#users.push({ tokens: [], ...facts } as unknown as User)) && null;
      }
      case "groups": {
        if (method === "GET") return this.#groups;
        if (method === "DELETE") return done((this.#groups = this.#groups.filter(({ groupid }) => groupid !== name)));
        const old = this.#groups.find(({ groupid }) => groupid === name);
        return (old ? Object.assign(old, given) : this.#groups.push(given as { groupid: string; comment: string })) && null;
      }
      case "roles": {
        if (method === "GET") return this.#roles;
        if (method === "DELETE") return done((this.#roles = this.#roles.filter(({ roleid }) => roleid !== name)));
        const old = this.#roles.find(({ roleid }) => roleid === name);
        return (old ? Object.assign(old, given) : this.#roles.push({ special: 0, ...given } as never)) && null;
      }
      default: return undefined;
    }
  }
}
