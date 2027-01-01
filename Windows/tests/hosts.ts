type Options = Record<string, string>;
type Begin = (type: string, id: string, log?: string[], lasts?: number) => string;

/** An answer with what Proxmox puts beside it. */
export class Beside {
  readonly data: unknown;
  readonly beside: Record<string, unknown>;
  constructor(data: unknown, beside: Record<string, unknown>) {
    this.data = data;
    this.beside = beside;
  }
}

const given = (asked: URLSearchParams): Options => Object.fromEntries([...asked].filter(([name]) => !["digest", "delete"].includes(name)));
const merged = (old: Options, asked: URLSearchParams): Options => {
  const own = { ...old, ...given(asked) };
  for (const name of asked.get("delete")?.split(",") ?? []) delete own[name];
  return own;
};

/** The server itself: its network, its disks. All invented. */
export class Hosts {
  readonly #begin: Begin;
  #inUse: Options[] = [
    { iface: "eno1", type: "eth", active: "1", method: "manual" }, { iface: "enp3s0", type: "eth", method: "manual" }, { iface: "enp4s0", type: "eth", method: "manual" },
    { iface: "vmbr0", type: "bridge", active: "1", autostart: "1", cidr: "192.168.1.125/24", address: "192.168.1.125", netmask: "24", gateway: "192.168.1.1", bridge_ports: "eno1", comments: "Maison\n" },
    { iface: "vmbr1", type: "bridge", active: "1", autostart: "1", cidr: "10.10.0.1/24", bridge_ports: "", comments: "Labo réseau\n" },
  ];
  #written = structuredClone(this.#inUse);
  #disks: Record<string, unknown>[] = [
    { devpath: "/dev/nvme0n1", model: "Samsung SSD 980 500GB", type: "nvme", size: 500_107_862_016, health: "PASSED", wearout: 97, used: "partitions", gpt: 1 }, { devpath: "/dev/nvme0n1p1", parent: "/dev/nvme0n1", size: 1_031_168, used: "BIOS boot", gpt: 1 },
    { devpath: "/dev/nvme0n1p2", parent: "/dev/nvme0n1", size: 1_073_741_824, used: "EFI", mounted: 1, gpt: 1 }, { devpath: "/dev/nvme0n1p3", parent: "/dev/nvme0n1", size: 499_032_000_000, used: "LVM", gpt: 1 },
    { devpath: "/dev/sda", model: "WD Red Plus 4TB", type: "hdd", size: 4_000_787_030_016, health: "PASSED", wearout: "N/A", gpt: 0 }, { devpath: "/dev/sdb", model: "WD Red Plus 4TB", type: "hdd", size: 4_000_787_030_016, health: "PASSED", wearout: "N/A", gpt: 0 },
  ];
  #zfs: Record<string, unknown>[] = [];
  #sources = [["/etc/apt/sources.list", "http://deb.debian.org/debian", "trixie", "main", true], ["/etc/apt/sources.list", "http://security.debian.org", "trixie-security", "main", true], ["/etc/apt/sources.list.d/pve-enterprise.sources", "https://enterprise.proxmox.com/debian/pve", "trixie", "pve-enterprise", true], ["/etc/apt/sources.list.d/tailscale.list", "https://pkgs.tailscale.com/stable/debian", "trixie", "main", true]] as [string, string, string, string, boolean][];

  constructor(begin: Begin) {
    this.#begin = begin;
  }

  /** @param path after `/nodes/aris/` @returns nothing for what it does not know */
  answer(method: string, path: string, asked: URLSearchParams): unknown {
    const [part = "", ...rest] = path.split("/");
    if (part === "network") return this.#network(method, rest[0], asked);
    if (part === "disks") return this.#ofDisks(method, rest, asked);
    if (part === "apt") return this.#ofPackages(method, rest[0] ?? "", asked);
    if (path === "subscription" && method === "GET") return { status: "notfound", message: "There is no subscription key" };
    if (path === "services/pve-firewall/state") return { state: "running" };
    return undefined;
  }

  #network(method: string, name: string | undefined, asked: URLSearchParams): unknown {
    const line = (own: Options) => Object.entries(own).filter(([option]) => option !== "active").map(([option, value]) => `\t${option} ${value.trim()}`), before = new Map(this.#inUse.map(own => [own.iface, own])), after = new Map(this.#written.map(own => [own.iface, own]));
    const changes = [...new Set([...before.keys(), ...after.keys()])].filter(iface => JSON.stringify(before.get(iface)) !== JSON.stringify(after.get(iface))).flatMap(iface => [` iface ${iface}`, ...line(before.get(iface) ?? {}).map(text => `-${text}`), ...line(after.get(iface) ?? {}).map(text => `+${text}`)]);
    if (method === "GET") return new Beside(this.#written, changes.length ? { changes: ["--- /etc/network/interfaces", "+++ /etc/network/interfaces.new", ...changes].join("\n") } : {});
    if (!name && method === "PUT") return (this.#inUse = structuredClone(this.#written)), this.#begin("srvreload", "networking");
    if (!name && method === "DELETE") return (this.#written = structuredClone(this.#inUse)), null;
    if (method === "POST") this.#written.push(given(asked));
    else if (method === "DELETE") this.#written = this.#written.filter(({ iface }) => iface !== name);
    else this.#written = this.#written.map(own => (own.iface === name ? merged(own, asked) : own));
    return null;
  }

  #ofPackages(method: string, part: string, asked: URLSearchParams): unknown {
    const files = [...new Set(this.#sources.map(([file]) => file))], own = this.#sources.filter(([file]) => file === asked.get("path"));
    const packages = ([["proxmox-kernel-6.17.9-1-pve-signed", undefined, "6.17.9-1", "Proxmox"], ["proxmox-kernel-6.17", "6.17.4-2", "6.17.9-1", "Proxmox"], ["pve-manager", "9.1.2", "9.1.4", "Proxmox"], ["libssl3t64", "3.5.1-1+deb13u1", "3.5.4-1~deb13u2", "Debian"], ["openssl", "3.5.1-1+deb13u1", "3.5.4-1~deb13u2", "Debian"], ["tailscale", "1.90.1", "1.92.3", "Tailscale"], ["tzdata", "2025b-4", "2025b-4+deb13u1", "Debian"], ["bash", "5.2.37-2+b5", "5.2.37-2+b7", "Debian"], ...["curl", "git", "less", "nano", "vim-tiny", "tar"].map(name => [name, "1.0-1", "1.0-2", "Debian"])] as [string, string | undefined, string, string][]).map(([Package, OldVersion, Version, Origin]) => ({ Package, Title: `${Package} package`, Origin, Version, ...(OldVersion ? { OldVersion } : {}) }));
    switch (part) {
      case "update": return method === "POST" ? this.#begin("aptupdate", "", ["starting apt-get update", ...(this.#sources.some(([, address, , , isOn]) => isOn && address.includes("enterprise")) ? ["Err:5 https://enterprise.proxmox.com/debian/pve trixie InRelease", "  401  Unauthorized [IP: 203.0.113.4 443]"] : [])]) : packages;
      case "changelog": {
        const name = asked.get("name")!, flaws: Record<string, string> = { "proxmox-kernel-6.17.9-1-pve": "cherry-pick fixes for CVE-2026-31431 and CVE-2026-31432", openssl: "CVE-2026-9230 (Out-of-bounds read)" }, found = packages.find(own => own.Package === name || own.Package === `${name}-signed`)!;
        return `${name} (${found.Version.replace(/\+b\d+$/, "")}) trixie; urgency=medium\n\n  * ${flaws[name] ?? "Correct a few mistakes"}\n    in a second line.\n    - with a detail\n\n -- Somebody <somebody@example.org>  Mon, 24 Aug 2026 11:08:11 +0200\n\n${name} (${(found.OldVersion ?? "0").replace(/\+b\d+$/, "")}) trixie; urgency=medium\n\n  * Before\n\n -- Somebody <somebody@example.org>  Mon, 3 Aug 2026 11:08:11 +0200\n`;
      }
      case "versions": return [["proxmox-ve", "9.1.0", { RunningKernel: "6.17.4-2-pve" }], ["pve-manager", "9.1.2", { ManagerVersion: "9.1.2/1a2b3c4d" }], ["proxmox-kernel-6.17.4-2-pve-signed", "6.17.4-2"], ["pve-qemu-kvm", "10.1.2-3"], ["lxc-pve", "6.0.5-3"], ["zfsutils-linux", "2.3.4-pve1"]].map(([Package, OldVersion, more]) => ({ Package, OldVersion, CurrentState: "Installed", ...(more as object) }));
      case "repositories": {
        if (method === "POST") { own[Number(asked.get("index"))]![4] = asked.get("enabled") === "1"; return null; }
        const hasFree = this.#sources.find(([, , , kind]) => kind === "pve-no-subscription");
        if (method === "PUT") { hasFree ? (hasFree[4] = true) : this.#sources.push(["/etc/apt/sources.list.d/proxmox.sources", "http://download.proxmox.com/debian/pve", "trixie", "pve-no-subscription", true]); return null; }
        const all = files.map(path => ({ path, repositories: this.#sources.filter(([file]) => file === path) }));
        return {
          digest: "0", files: all.map(({ path, repositories }) => ({ path, repositories: repositories.map(([, address, suite, kind, isOn]) => ({ URIs: [address], Suites: [suite], Components: [kind], Enabled: isOn })) })), errors: [{ path: "/etc/apt/sources.list.d/ceph.list.ancien", error: "invalid extension" }],
          infos: all.flatMap(({ path, repositories }) => repositories.flatMap(([, address], index) => (address.includes("debian.org") ? [{ path, index, kind: "origin", message: "Debian" }] : address.includes("proxmox") ? [{ path, index, kind: "origin", message: "Proxmox" }] : []))),
          "standard-repos": [["enterprise", "pve-enterprise"], ["no-subscription", "pve-no-subscription"], ["test", "pve-test"]].map(([handle, kind]) => { const found = this.#sources.find(source => source[3] === kind); return { handle, name: handle, ...(found ? { status: found[4] } : {}) }; }),
        };
      }
      default: return undefined;
    }
  }

  #ofDisks(method: string, [kind = "", name]: string[], asked: URLSearchParams): unknown {
    const disk = asked.get("disk") ?? asked.get("device");
    if (method === "GET") {
      switch (kind) {
        case "list": return this.#disks;
        case "smart": return disk?.startsWith("/dev/nvme")
          ? { health: "PASSED", type: "text", text: "\nSMART/Health Information (NVMe Log 0x02)\nCritical Warning:                   0x00\nTemperature:                        41 Celsius\nAvailable Spare:                    100%\nAvailable Spare Threshold:          10%\nPercentage Used:                    3%\nData Units Read:                    9,482,113 [4.85 TB]\nData Units Written:                 14,930,911 [7.64 TB]\nHost Read Commands:                 101,422,837\nPower Cycles:                       62\nPower On Hours:                     14,384\nUnsafe Shutdowns:                   11\nMedia and Data Integrity Errors:    0\nTemperature Sensor 1:               41 Celsius\n" }
          : { health: "PASSED", type: "ata", attributes: [["  9", "Power_On_Hours", 78, 0, "16120"], ["  5", "Reallocated_Sector_Ct", 200, 140, "0"], ["194", "Temperature_Celsius", 118, 0, "32 (Min/Max 18/45)"], ["  3", "Spin_Up_Time", 21, 21, "6208"]].map(([id, name, value, threshold, raw]) => ({ id, name, value, worst: value, threshold, raw })) };
        case "lvm": return { leaf: 0, children: [{ name: "pve", size: 499_032_000_000, free: 17_179_869_184, leaf: 0, children: [{ name: "/dev/nvme0n1p3", size: 499_032_000_000, free: 17_179_869_184, leaf: 1 }] }] };
        case "lvmthin": return [{ lv: "data", vg: "pve", used: 61_400_000_000, lv_size: 366_000_000_000, metadata_size: 3.7e9, metadata_used: 8e7 }];
        case "zfs": return name ? { name, children: [{ name: "mirror-0", children: this.#disks.filter(({ used }) => used === "ZFS").map(({ devpath }) => ({ name: devpath, leaf: 1 })) }] } : this.#zfs;
        case "directory": return [];
      }
      return undefined;
    }
    const mark = (chosen: string[], news: object) => void setTimeout(() => { this.#disks = this.#disks.map(own => (chosen.includes(String(own.devpath)) ? { ...own, ...news } : own)); }, 900).unref();
    if (method === "DELETE") return mark(this.#disks.filter(({ used }) => used === "ZFS").map(({ devpath }) => String(devpath)), { used: undefined }), (this.#zfs = this.#zfs.filter(pool => pool.name !== name)), this.#begin("zfsremove", name ?? "");
    if (kind === "wipedisk" || kind === "initgpt") return mark([disk ?? ""], kind === "initgpt" ? { gpt: 1 } : { used: undefined, gpt: 0 }), this.#begin(kind === "initgpt" ? "diskinit" : "wipedisk", disk?.split("/").at(-1) ?? "");
    const devices = asked.get("devices")?.split(",") ?? [disk ?? ""];
    mark(devices, { used: kind === "zfs" ? "ZFS" : kind === "directory" ? "ext4" : "LVM" });
    if (kind === "zfs") this.#zfs.push({ name: asked.get("name"), size: 3.98e12 * (asked.get("raidlevel") === "mirror" ? 1 : devices.length), alloc: 8e5, free: 3.98e12, health: "ONLINE", frag: 0, dedup: 1 });
    return this.#begin(`${kind}create`, asked.get("name") ?? "");
  }
}
