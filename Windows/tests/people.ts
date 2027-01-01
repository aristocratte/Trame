type User = { userid: string; enable: number; expire: number; firstname?: string; lastname?: string; email?: string; comment?: string; groups?: string; tokens: Record<string, unknown>[] };
type Entry = { path: string; type: string; ugid: string; roleid: string; propagate: number };

const machine = "VM.Audit VM.Console VM.PowerMgmt VM.Config.CDROM VM.Config.Cloudinit VM.Backup VM.GuestAgent.Audit".split(" "), settings = "VM.Config.CPU VM.Config.Memory VM.Config.Disk VM.Config.Network VM.Config.HWType VM.Config.Options VM.Snapshot VM.Snapshot.Rollback VM.Allocate VM.Clone VM.Migrate VM.Monitor VM.GuestAgent.Unrestricted".split(" ");
const rest = "Datastore.Allocate Datastore.AllocateSpace Datastore.AllocateTemplate Datastore.Audit Sys.Audit Sys.Console Sys.Modify Sys.PowerMgmt Sys.Syslog User.Modify Group.Allocate Realm.Allocate Realm.AllocateUser Pool.Allocate Pool.Audit SDN.Use SDN.Audit SDN.Allocate Mapping.Use Mapping.Audit Mapping.Modify Permissions.Modify".split(" ");

/** Proxmox answers nothing to what it has done. */
const done = (_: unknown): null => null;

/** Who can enter a small server, and what they can do there. */
export class People {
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
      case "users": {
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
