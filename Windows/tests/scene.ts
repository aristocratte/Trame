import { datesBetween, nextAfter, readCalendar } from "../src/page/proxmox/calendar.ts";
import { given } from "./beside.ts";
import { Consoles } from "./consoles.ts";
import { Hosts } from "./hosts.ts";
import { Notices } from "./notices.ts";
import { People } from "./people.ts";
import { recorded } from "./recorded.ts";
import { Refused, Walls } from "./walls.ts";

type Options = Record<string, string>;
type Snapshot = { name: string; snaptime: number; description: string; parent?: string; vmstate?: 0 | 1 };
type Guest = { kind: "lxc" | "qemu"; config: Options; next: Options; snapshots: Snapshot[]; parent?: string };
type Entry = { upid: string; type: string; id: string; starttime: number; endtime?: number; status?: string; user: string; log: string[] };
type File = { volid: string; content: string; format: string; size: number; ctime: number; vmid?: number; notes?: string; protected?: 0 | 1 };

const now = () => Math.floor(Date.now() / 1000), day = 86_400, texts = (options: object): Options => Object.fromEntries(Object.entries(options).map(([name, value]) => [name, String(value)]));
const GiB = 1024 ** 3;

/** What a small server answers, and what becomes of what is asked of it. What was not recorded is invented. */
export class Scene {
  readonly #resources = structuredClone(recorded("resources")) as Record<string, unknown>[];
  readonly #guests = new Map<string, Guest>();
  readonly #tasks: Entry[] = [];
  readonly #walls = new Walls();
  readonly people = new People((...task) => this.#begin(...task));
  readonly #hosts = new Hosts((...task) => this.#begin(...task));
  readonly notices = new Notices();
  readonly consoles = new Consoles();
  readonly #storages = new Map<string, Options>([["local", { type: "dir", path: "/var/lib/vz", content: "backup,iso,vztmpl,snippets" }], ["local-lvm", { type: "lvmthin", vgname: "pve", thinpool: "data", content: "images,rootdir" }], ["nas", { type: "nfs", server: "192.168.1.20", export: "/volume1/pve", content: "backup", disable: "1" }]]);
  /** The files that came, with what says that nothing of them is missing. */
  readonly received: Options[] = [];
  /** What was asked for each machine that has been made. */
  readonly made: Options[] = [];
  #files: File[];
  #jobs: Record<string, unknown>[] = [
    { id: "backup-5e1f0c2a-77b1", type: "vzdump", enabled: 1, schedule: "02:30", all: 1, exclude: "108", storage: "local", mode: "snapshot", compress: "zstd", "prune-backups": { "keep-daily": "7", "keep-weekly": "4" }, "notes-template": "{{guestname}}", "repeat-missed": 1 },
    { id: "backup-9c20d1f4-10aa", type: "vzdump", enabled: 0, schedule: "sat 04:00", vmid: "110", storage: "local", mode: "stop", compress: "zstd", "exclude-path": ["/var/cache/*"], comment: "Complète" },
  ];
  #pools = [{ poolid: "labo", comment: "Essais", vms: ["109"], storage: ["local"] }];
  #rank = 0;
  readonly #others: string[] = [];

  constructor() {
    const known = recorded("configurations") as Record<string, object>, guest = (id: string, kind: Guest["kind"], config: object, more: Partial<Guest> = {}) => this.#guests.set(id, { kind, config: texts(config), next: texts(config), snapshots: [], ...more });
    guest("100", "lxc", { arch: "amd64", cores: 1, hostname: "accueil-web", memory: 256, net0: "name=eth0,bridge=vmbr0,gw=192.168.1.1,hwaddr=BC:24:11:00:00:64,ip=192.168.1.74/24,type=veth", onboot: 1, ostype: "debian", rootfs: "local-lvm:vm-100-disk-0,size=2G", swap: 128, unprivileged: 1 });
    guest("108", "lxc", { arch: "amd64", cores: 1, hostname: "vitrine-web", memory: 512, net0: "name=eth0,bridge=vmbr0,hwaddr=BC:24:11:3B:52:C1,ip=dhcp,type=veth", onboot: 1, ostype: "debian", rootfs: "local-lvm:vm-108-disk-0,size=4G", swap: 256, unprivileged: 1 });
    guest("109", "lxc", known["109"]!, {
      parent: "nouvelle-base",
      snapshots: [
        { name: "avant-sso", snaptime: now() - 64 * day, description: "Avant la connexion unique" },
        { name: "essai-php", snaptime: now() - 40 * day, description: "", parent: "avant-sso" },
        { name: "nouvelle-base", snaptime: now() - 21 * day, description: "Base de données migrée\nAvec les fichiers privés", parent: "avant-sso" },
      ],
    });
    guest("110", "qemu", known["110"]!);
    const backup = (vmid: number, kind: string, age: number, size: number, more: Partial<File> = {}): File => {
      const ctime = now() - age * day, [date = "", time = ""] = new Date(ctime * 1000).toISOString().split("T");
      return { volid: `local:backup/vzdump-${kind}-${vmid}-${date.replaceAll("-", "_")}-${time.slice(0, 8).replaceAll(":", "_")}.tar.zst`, content: "backup", format: "tar.zst", size, ctime, vmid, ...more };
    };
    this.#files = [
      backup(109, "lxc", 64, 17.3e9, { notes: "labo-intranet-dev" }), backup(109, "lxc", 9, 17.9e9, { notes: "Avant la mise à jour", protected: 1 }), backup(120, "lxc", 55, 2e9, { notes: "labo-jenkins avant retrait" }),
      { volid: "local:iso/debian-13.6.0-amd64-netinst.iso", content: "iso", format: "iso", size: 7.9e8, ctime: now() - 30 * day }, { volid: "local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst", content: "vztmpl", format: "tzst", size: 1.3e8, ctime: now() - 3 * day },
      { volid: "local:snippets/home-lab-110-user.yaml", content: "snippets", format: "snippet", size: 2648, ctime: now() - 115 * day },
      ...[["100", 2], ["108", 4], ["109", 32]].map(([id, size]): File => ({ volid: `local-lvm:vm-${id}-disk-0`, content: "rootdir", format: "raw", size: Number(size) * GiB, ctime: now() - 90 * day, vmid: Number(id) })),
      { volid: "local-lvm:vm-110-disk-1", content: "images", format: "raw", size: 80 * GiB, ctime: now() - 115 * day, vmid: 110 },
    ];
    const past = (age: number, type: string, id: string, lasted: number, status = "OK", log = ["TASK OK"]) => this.#tasks.push({ upid: `UPID:aris:0000${this.#rank}:000:${(now() - age).toString(16)}:${type}:${id}:root@pam:`, type, id, starttime: now() - age, endtime: now() - age + lasted, status, user: "root@pam", log: this.#rank++ >= 0 ? log : log });
    past(31_000, "vzstart", "109", 10);
    past(2 * day, "vzdump", "109", 412, "job errors", ["INFO: starting new backup job: vzdump 109 --storage local --mode snapshot", "INFO: Starting Backup of VM 109 (lxc)", "ERROR: Backup of VM 109 failed - no space left on device", "INFO: Backup job finished with errors", "TASK ERROR: job errors"]);
    for (const age of [4, 5, 6]) past(age * day, "vzsnapshot", "109", 2);
    past(9 * day, "vzdump", "109", 388, "OK", ["INFO: starting new backup job: vzdump 109 --storage local --mode snapshot", "INFO: Starting Backup of VM 109 (lxc)", "INFO: creating vzdump archive", "INFO: archive file size: 16.67GB", "INFO: Finished Backup of VM 109 (00:06:28)", "INFO: Backup job finished successfully", "TASK OK"]);
    past(10 * day, "vncproxy", "110", 340);
  }

  /** Another host in the same cluster, with storages of the same names. It answers as the first one does. */
  join(node: string, more: { lacks?: string[] } = {}): void {
    this.#others.push(node);
    for (const own of structuredClone(this.#resources.filter(({ node }) => node === "aris"))) {
      if (own.type === "node") this.#resources.push({ ...own, id: `node/${node}`, node, cpu: 0.21, mem: 4.1e9 });
      if (own.type === "storage" && !more.lacks?.includes(String(own.storage))) this.#resources.push({ ...own, id: `storage/${node}/${own.storage}`, node });
    }
  }

  /** @returns nothing for what it does not know */
  answer(method: string, path: string, asked: URLSearchParams): unknown {
    const other = path.match(/^\/nodes\/([^/]+)\//)?.[1];
    if (other && this.#others.includes(other)) return this.answer(method, path.replace(`/nodes/${other}/`, "/nodes/aris/"), asked);
    const own = path.startsWith("/nodes/aris/") ? this.#hosts.answer(method, path.slice(12), asked) : undefined;
    if (own !== undefined) return own;
    const notice = path.startsWith("/cluster/") ? (this.notices.answer(method, path.slice(9), asked) ?? this.#hosts.system.ofCluster(method, path.slice(9), asked)) : undefined;
    if (notice !== undefined) return notice;
    const job = path.match(/^\/cluster\/backup(?:\/([^/]+))?$/);
    if (job) return this.#ofJobs(method, job[1], asked);
    const wall = path.match(/^(.+)\/firewall\/(.+)$/);
    if (wall) return this.#walls.answer(method, wall[1]!, wall[2]!, asked);
    if (path.startsWith("/access/")) return this.people.answer(method, path.slice(8), asked);
    const machine = path.match(/^\/nodes\/aris\/(?:lxc|qemu)\/(\d+)(?:\/(.+))?$/), guest = this.#guests.get(machine?.[1] ?? "");
    if (machine && guest) return this.#ofGuest(method, machine[1]!, guest, machine[2] ?? "", asked);
    const task = path.match(/^\/nodes\/aris\/tasks\/([^/]+)(?:\/(.+))?$/);
    if (task) return this.#ofTask(method, this.#tasks.find(({ upid }) => upid === task[1]), task[2]);
    const content = path.match(/^\/nodes\/aris\/storage\/([^/]+)\/content(?:\/(.+))?$/);
    if (content) return this.#ofStorage(method, content[1]!, content[2], asked);
    const scan = path.match(/^\/nodes\/aris\/scan\/(\w+)$/)?.[1];
    if (scan) return { nfs: [{ path: "/volume1/proxmox" }, { path: "/volume1/photos" }], lvmthin: [{ lv: "data" }], lvm: [{ vg: "pve" }], zfs: [] }[scan] ?? [];
    const named = path.match(/^\/storage(?:\/(.+))?$/);
    if (named) return this.#ofDefinitions(method, named[1], asked);
    const made = path.match(/^\/nodes\/aris\/(lxc|qemu)$/);
    if (made && method === "POST") return this.#make(made[1] as Guest["kind"], asked);
    const act = path.match(/^\/nodes\/aris\/storage\/([^/]+)\/(prunebackups|download-url|upload)$/);
    if (act) return this.#onStorage(method, act[1]!, act[2]!, asked);
    switch (path) {
      case "/nodes": return ["aris", ...this.#others].map(node => ({ node }));
      case "/pools": return this.#ofPools(method, asked);
      case "/cluster/status": return ["aris", ...this.#others].map((name, index) => ({ type: "node", name, ip: `192.168.1.${125 + index}`, online: 1, local: index ? 0 : 1 }));
      case "/cluster/jobs/schedule-analyze": {
        const event = readCalendar(asked.get("schedule") ?? "");
        if (!event) throw new Refused("invalid schedule");
        return datesBetween(event, now(), now() + 800 * day, Number(asked.get("iterations") ?? 10)).map(timestamp => ({ timestamp, utc: "" }));
      }
      case "/cluster/nextid": return "101";
      case "/nodes/aris/aplinfo":
        if (method === "POST") return this.#fetch(asked.get("storage") ?? "", `vztmpl/${asked.get("template")}`, "vztmpl");
        return [["debian-12-standard_12.12-1_amd64.tar.zst", "Debian 12 Bookworm (standard)"], ["debian-13-standard_13.6-1_amd64.tar.zst", "Debian 13 Trixie (standard)"], ["ubuntu-24.04-standard_24.04-2_amd64.tar.zst", "Ubuntu 24.04 Noble (standard)"], ["ubuntu-26.04-standard_26.04-1_amd64.tar.zst", "Ubuntu 26.04 (standard)"], ["alpine-3.24-default_20260612_amd64.tar.xz", "LXC default image for alpine 3.24"], ["fedora-43-default_20251110_amd64.tar.xz", "LXC default image for fedora 43"], ["archlinux-base_20260420-1_amd64.tar.zst", "ArchLinux base image"], ["rockylinux-10-default_20251001_amd64.tar.xz", "LXC default image for rockylinux 10"], ["opensuse-16.0-default_20251101_amd64.tar.xz", "LXC default image for opensuse 16.0"], ["debian-13-turnkey-wordpress_19.1-1_amd64.tar.gz", "TurnKey WordPress"], ["debian-13-turnkey-nextcloud_19.0-1_amd64.tar.gz", "TurnKey Nextcloud"], ["debian-13-turnkey-wireguard_19.0-1_amd64.tar.gz", "TurnKey WireGuard"], ["debian-13-turnkey-gitea_19.0-1_amd64.tar.gz", "TurnKey Gitea"]].map(([template, headline]) => ({ template, headline, description: "" }));
      case "/nodes/aris/query-url-metadata": return asked.get("url")?.includes("page") ? { filename: "page.html", size: 1200 } : { filename: asked.get("url")?.split("/").at(-1), size: 662_700_032 };
      case "/cluster/resources": return this.#resources;
      case "/cluster/tasks": return this.#tasks.toSorted((a, b) => b.starttime - a.starttime);
      case "/cluster/backup-info/not-backed-up": return [100, 108, 109, 110].map(vmid => ({ vmid }));
      case "/nodes/aris/status": return recorded("host");
      case "/nodes/aris/tasks": return this.#tasks.filter(({ id }) => !asked.has("vmid") || id === asked.get("vmid"));
      case "/nodes/aris/rrddata": return invented(asked.get("timeframe") ?? "hour", 0.0182, 9.2e9, 16_537_030_656);
      case "/nodes/aris/capabilities/qemu/cpu": return ["host", "kvm64", "max", "qemu64", "x86-64-v2-AES", "x86-64-v3", "EPYC", "Skylake-Client"].map(name => ({ name }));
      case "/nodes/aris/capabilities/qemu/machines": return ["9.2", "9.0", "8.1"].flatMap(version => ["q35", "i440fx"].map(kind => ({ id: `pc-${kind}-${version}`, version })));
      case "/nodes/aris/hardware/pci": return [{ id: "0000:00:02.0", vendor_name: "Intel Corporation", device_name: "UHD Graphics 630" }, { id: "0000:00:1f.6", vendor_name: "Intel Corporation", device_name: "Ethernet Connection" }];
      case "/nodes/aris/hardware/usb": return [{ vendid: "1a86", prodid: "7523", class: 0, manufacturer: "QinHeng", product: "USB Serial" }];
      case "/nodes/aris/vzdump/extractconfig": return Object.entries(this.#guests.get("109")!.config).map(([name, value]) => `${name}: ${value}`).join("\n");
      case "/nodes/aris/termproxy": return this.consoles.pass("terminal", "aris");
      case "/nodes/aris/vzdump": return this.#begin("vzdump", asked.get("vmid") ?? "", ["INFO: starting new backup job", "INFO:  34% (11.0 GiB of 32.0 GiB) in 21s, read: 512.0 MiB/s, write: 180.1 MiB/s"]);
      default: return path.startsWith("/cluster/mapping/") ? [] : undefined;
    }
  }

  #ofJobs(method: string, id: string | undefined, asked: URLSearchParams): unknown {
    const given = Object.fromEntries([...new Set(asked.keys())].map(name => [name, name === "exclude-path" ? asked.getAll(name) : asked.get(name)!])), old = this.#jobs.find(job => job.id === id);
    if (method === "GET") return this.#jobs.map(job => { const event = readCalendar(String(job.schedule)), next = event && nextAfter(event, now()); return { ...job, ...(Number(job.enabled) && next ? { "next-run": next } : {}) }; });
    if (method === "POST") return this.#jobs.push({ type: "vzdump", ...given }) && null;
    if (method === "DELETE") return (this.#jobs = this.#jobs.filter(job => job !== old)), null;
    for (const name of asked.get("delete")?.split(",") ?? []) delete old![name];
    const { delete: _, ...rest } = given;
    return Object.assign(old!, rest) && null;
  }

  #ofPools(method: string, asked: URLSearchParams): unknown {
    const id = asked.get("poolid"), pool = this.#pools.find(({ poolid }) => poolid === id), listed = (name: string) => asked.get(name)?.split(",").filter(Boolean) ?? [];
    if (method === "GET") return id ? [{ ...pool, members: [...(pool?.vms ?? []).map(vmid => ({ type: "lxc", vmid: Number(vmid) })), ...(pool?.storage ?? []).map(storage => ({ type: "storage", storage }))] }] : this.#pools.map(({ poolid, comment }) => ({ poolid, comment }));
    if (method === "POST") return this.#pools.push({ poolid: id ?? "", comment: asked.get("comment") ?? "", vms: [], storage: [] }) && null;
    if (method === "DELETE") return (this.#pools = this.#pools.filter(other => other !== pool)), null;
    if (!pool) return undefined;
    if (asked.has("comment")) pool.comment = asked.get("comment")!;
    for (const part of ["vms", "storage"] as const) pool[part] = asked.has("delete") ? pool[part].filter(name => !listed(part).includes(name)) : [...pool[part], ...listed(part)];
    return null;
  }

  #ofDefinitions(method: string, name: string | undefined, asked: URLSearchParams): unknown {
    if (method === "GET") return [...this.#storages].map(([storage, options]) => ({ storage, ...options, digest: "0" }));
    if (method === "DELETE") return this.#resources.splice(this.#resources.findIndex(({ storage }) => storage === name), 1) && (this.#storages.delete(name ?? ""), null);
    const id = name ?? asked.get("storage") ?? "", options = { ...this.#storages.get(id), ...Object.fromEntries([...asked].filter(([option]) => !["storage", "delete", "digest", "password"].includes(option))) };
    for (const option of asked.get("delete")?.split(",") ?? []) delete options[option];
    this.#storages.set(id, options);
    if (!name) this.#resources.push({ id: `storage/aris/${id}`, type: "storage", node: "aris", storage: id, status: "available", content: options.content, plugintype: options.type, disk: 3.1e12, maxdisk: 7.9e12, shared: 1 });
    return null;
  }

  #make(kind: Guest["kind"], asked: URLSearchParams): string {
    const id = asked.get("vmid")!, { vmid: _, start, ostemplate, password, "ssh-public-keys": keys, ...options } = Object.fromEntries(asked), name = options.hostname ?? options.name ?? id, family = kind === "lxc" ? "vz" : "qm";
    if (this.#guests.has(id)) throw new Refused(`unable to create ${kind === "lxc" ? "CT" : "VM"} ${id} - CT ${id} already exists on node 'aris'`);
    this.made.push(Object.fromEntries(asked));
    const state: Record<string, unknown> = { type: kind, id: `${kind}/${id}`, vmid: Number(id), node: "aris", name, status: "stopped", lock: "create", maxmem: Number(options.memory ?? 512) * 1024 ** 2, maxcpu: Number(options.cores ?? 1), maxdisk: 8 * GiB, mem: 0, cpu: 0, disk: 0, uptime: 0 };
    this.#resources.push(state);
    this.#guests.set(id, { kind, config: options as Options, next: { ...options } as Options, snapshots: [] });
    setTimeout(() => {
      delete state.lock;
      if (start !== "1") return;
      this.#begin(`${family}start`, id);
      setTimeout(() => Object.assign(state, { status: "running", uptime: 2, mem: 4e7 }), 700).unref();
    }, 1_600).unref();
    return this.#begin(`${family}create`, id, [`extracting archive '/var/lib/vz/template/cache/${ostemplate?.split("/").at(-1)}'`, "Total bytes read: 552048640 (527MiB, 312MiB/s)", "Detected container architecture: amd64", "Creating SSH host key 'ssh_host_ed25519_key' - this may take some time ..."], 1.6);
  }

  #fetch(storage: string, place: string, content: string): string {
    const name = place.split("/").at(-1) ?? "";
    setTimeout(() => this.#files.push({ volid: `${storage}:${place}`, content, format: content === "iso" ? "iso" : "tzst", size: 6.6e8, ctime: now() }), 1_500).unref();
    return this.#begin("download", name, [`downloading ${name}`, "     0K ........ ........ ........ ........ 24% 88.1M 5s", " 32768K ........ ........ ........ ........ 48% 91.0M 3s"], 1.5);
  }

  #onStorage(method: string, storage: string, part: string, asked: URLSearchParams): unknown {
    if (part === "download-url") return this.#fetch(storage, `iso/${asked.get("filename")}`, "iso");
    if (part === "upload") {
      if (!asked.get("filename") || !asked.get("content")) throw new Refused("missing content type");
      const content = asked.get("content")!, name = asked.get("filename")!;
      this.received.push(given(asked));
      this.#files.push({ volid: `${storage}:${content}/${name}`, content, format: content === "iso" ? "iso" : "tzst", size: Number(asked.get("size")), ctime: now() });
      return this.#begin("imgcopy", "");
    }
    const keep = Number(asked.get("prune-backups")?.match(/keep-last=(\d+)/)?.[1] ?? 99), backups = this.#files.filter(({ content, volid }) => content === "backup" && volid.startsWith(`${storage}:`)).sort((a, b) => b.ctime - a.ctime), seen = new Map<number, number>();
    const marked = backups.map(({ volid, vmid = 0, ctime, protected: isProtected }) => { const rank = seen.get(vmid) ?? 0; if (!isProtected) seen.set(vmid, rank + 1); return { volid, vmid, ctime, mark: isProtected ? "protected" : rank < keep ? "keep" : "remove" }; });
    if (method === "GET") return marked;
    this.#files = this.#files.filter(({ volid }) => !marked.some(entry => entry.mark === "remove" && entry.volid === volid));
    return this.#begin("prunebackups", storage);
  }

  #begin(type: string, id: string, log = ["TASK OK"], lasts = 1): string {
    const upid = `UPID:aris:0000${this.#rank}:0000:${now().toString(16)}${this.#rank++}:${type}:${id}:root@pam:`, entry: Entry = { upid, type, id, starttime: now(), user: "root@pam!trame", log };
    this.#tasks.push(entry);
    setTimeout(() => Object.assign(entry, { endtime: now(), status: "OK", log: [...log, "TASK OK"] }), lasts * 1000).unref();
    return upid;
  }

  #ofTask(method: string, entry: Entry | undefined, part: string | undefined): unknown {
    if (!entry) return undefined;
    if (method === "DELETE") return Object.assign(entry, { endtime: now(), status: "unexpected status" }) && null;
    if (part === "log") return entry.log.map((t, n) => ({ n: n + 1, t }));
    return entry.endtime ? { status: "stopped", exitstatus: entry.status } : { status: "running" };
  }

  #ofStorage(method: string, storage: string, volume: string | undefined, asked: URLSearchParams): unknown {
    const own = this.#files.filter(({ volid }) => volid.startsWith(`${storage}:`));
    if (!volume) return own.filter(({ content, vmid }) => (!asked.has("content") || content === asked.get("content")) && (!asked.has("vmid") || String(vmid) === asked.get("vmid")));
    const file = own.find(({ volid }) => volid === volume);
    if (method === "DELETE") this.#files = this.#files.filter(other => other !== file);
    if (method === "PUT" && file) Object.assign(file, asked.has("notes") ? { notes: asked.get("notes") } : {}, asked.has("protected") ? { protected: Number(asked.get("protected")) } : {});
    return method === "GET" ? file : null;
  }

  #ofGuest(method: string, id: string, guest: Guest, part: string, asked: URLSearchParams): unknown {
    const family = guest.kind === "lxc" ? "vz" : "qm", mac = guest.config.net0?.match(/([0-9A-F]{2}:){5}[0-9A-F]{2}/)?.[0]?.toLowerCase() ?? "", address = { 100: "192.168.1.74", 108: "192.168.1.82", 109: "192.168.1.90", 110: "192.168.1.46" }[Number(id)] ?? "";
    const snapshot = part.match(/^snapshot\/([^/]+)(?:\/(\w+))?$/), state = this.#resources.find(entry => String(entry.vmid) === id)!;
    if (snapshot) {
      const found = guest.snapshots.find(({ name }) => name === snapshot[1]);
      if (snapshot[2] === "config") return method === "PUT" && found ? ((found.description = asked.get("description") ?? ""), null) : found;
      if (snapshot[2] === "rollback") return (guest.parent = found?.name ?? ""), this.#begin(`${family}rollback`, id);
      guest.snapshots = guest.snapshots.filter(other => other !== found);
      return this.#begin(`${family}delsnapshot`, id);
    }
    if (part === "snapshot" && method === "POST") {
      const name = asked.get("snapname") ?? "", parent = guest.parent;
      guest.snapshots.push({ name, snaptime: now(), description: asked.get("description") ?? "", ...(parent ? { parent } : {}), vmstate: asked.get("vmstate") === "1" ? 1 : 0 });
      guest.parent = name;
      return this.#begin(`${family}snapshot`, id);
    }
    if (part === "termproxy" || part === "vncproxy") return this.consoles.pass(part === "termproxy" ? "terminal" : "screen", String(state.name));
    if (part.startsWith("status/") && method === "POST") {
      const action = part.slice(7), isOff = ["shutdown", "stop"].includes(action);
      // What was waiting for a start has it.
      if (action !== "suspend" && action !== "resume") guest.config = { ...guest.next };
      setTimeout(() => Object.assign(state, { status: isOff ? "stopped" : action === "suspend" ? "paused" : "running", uptime: isOff ? 0 : 4 }), 900).unref();
      return this.#begin(`${family}${action}`, id);
    }
    if (part === "config" && method !== "GET") {
      for (const name of asked.get("delete")?.split(",") ?? []) delete guest.next[name];
      for (const [name, value] of asked) if (!["delete", "digest", "background_delay", "revert"].includes(name)) guest.next[name] = value;
      const atOnce = new Set(["description", "tags", "onboot", "startup", "protection", "name", "hostname"]);
      for (const name of new Set([...Object.keys(guest.next), ...Object.keys(guest.config)])) if (atOnce.has(name) || state.status !== "running") guest.next[name] === undefined ? delete guest.config[name] : (guest.config[name] = guest.next[name]!);
      return null;
    }
    switch (part) {
      case "config": return guest.next;
      case "pending": return [...new Set([...Object.keys(guest.config), ...Object.keys(guest.next)])].map(key => ({ key, ...(guest.config[key] === undefined ? {} : { value: guest.config[key] }), ...(guest.next[key] === undefined ? { delete: 1 } : guest.next[key] === guest.config[key] ? {} : { pending: guest.next[key] }) })).concat({ key: "digest", value: "0" } as never, ...(guest.parent ? [{ key: "parent", value: guest.parent } as never] : []));
      case "snapshot": return [...guest.snapshots, { name: "current", description: "You are here!", ...(guest.parent ? { parent: guest.parent } : {}) }];
      case "rrddata": return invented(asked.get("timeframe") ?? "hour", 0.05, Number(state.mem), Number(state.maxmem));
      case "interfaces": return [{ "hardware-address": mac, "ip-addresses": [{ "ip-address": address }] }];
      case "agent/network-get-interfaces": return { result: [{ "hardware-address": mac, "ip-addresses": [{ "ip-address": address }] }] };
      case "agent/get-osinfo": return { result: { "pretty-name": "Debian GNU/Linux 13 (trixie)", "kernel-release": "6.12.48-amd64" } };
      case "agent/get-fsinfo": return { result: [{ mountpoint: "/", type: "ext4", "used-bytes": 21.4e9, "total-bytes": 84e9 }, { mountpoint: "/boot/efi", type: "vfat", "used-bytes": 9e6, "total-bytes": 1.3e8 }] };
      case "agent/get-users": return { result: [] };
      case "status/current": return { ...state, serial: guest.config.serial0 ? 1 : undefined, swap: 4.2e7, maxswap: 5.3e8 };
      case "monitor": return "VM status: running\r\n";
      case "": {
        if (method !== "DELETE") return [];
        this.#guests.delete(id);
        this.#resources.splice(this.#resources.findIndex(({ vmid }) => String(vmid) === id), 1);
        return this.#begin(`${family}destroy`, id);
      }
      case "cloudinit": return null;
      case "migrate": {
        if (method === "GET") return { running: state.status === "running" ? 1 : 0, allowed_nodes: this.#others, not_allowed_nodes: {}, local_disks: [{ volid: "local-lvm:vm-110-disk-1", size: 80 * GiB }], local_resources: [] };
        if (!this.#others.includes(asked.get("target") ?? "")) throw new Refused("no such cluster node");
        state.node = asked.get("target");
        return this.#begin(`${family}migrate`, id, ["starting migration", "volume 'local-lvm' copied", "migration finished successfully"]);
      }
      default: return method === "GET" ? undefined : this.#begin(`${family}${part.replace(/\W/g, "")}`, id);
    }
  }
}

/** Not measured anywhere: it only has the look of a quiet machine. */
function invented(timeframe: string, processor: number, memory: number, total: number): unknown[] {
  const step = { hour: 60, day: 1800, week: 10_800, month: 43_200 }[timeframe] ?? 604_800, end = Math.floor(now() / step) * step;
  return Array.from({ length: 70 }, (_, index) => {
    const wave = Math.sin(index / 4) * 0.0012 + Math.sin(index / 1.7) * 0.0008, burst = index === 58 ? 0.017 : index === 41 ? 0.005 : 0, used = memory * (1 + Math.sin(index / 9) * 0.016);
    return { time: end - (69 - index) * step, cpu: processor + wave + burst, maxcpu: 12, memused: used, memtotal: total, mem: used, maxmem: total, netin: 7400 + wave * 9e5 + burst * 2e5, netout: 3300 + wave * 5e5, diskread: 900 + burst * 4e6, diskwrite: 21_000 + wave * 4e6 };
  });
}
