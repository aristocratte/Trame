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

  constructor(begin: Begin) {
    this.#begin = begin;
  }

  /** @param path after `/nodes/aris/` @returns nothing for what it does not know */
  answer(method: string, path: string, asked: URLSearchParams): unknown {
    const [part = "", ...rest] = path.split("/");
    if (part === "network") return this.#network(method, rest[0], asked);
    if (part === "disks") return this.#ofDisks(method, rest, asked);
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
