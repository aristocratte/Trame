import type { Machine } from "../cluster.ts";
import type { Configuration, Setting } from "./configuration.ts";
import { diskIn, disksOf, isCloudInit } from "./disks.ts";
import { Fields } from "./fields.ts";
import { familyOf } from "./layout.ts";
import { field, main, type Spelling, spellings, whole } from "./setting.ts";

const { flag, ban, maybeFlag, text, encoded, count, maybeCount, limit, wholeLimit, mebibytes, maybeMebibytes, list } = spellings;
const mebibyte = 1024 ** 2;

/** Proxmox ends a container's notes with a new line, which nobody typed. */
const paragraphs: Spelling<string> = { read: value => value.replace(/\n$/, ""), write: value => (value ? `${value}\n` : undefined) };
/** Their values may hold anything but the character that separates them. */
const variables: Spelling<string[]> = { read: value => value.split("\0").filter(Boolean), write: values => (values.length ? values.join("\0") : undefined) };

const pluggable = ["network", "disk", "usb", "memory", "cpu", "cloudinit"];
const inOrder = (features: string[]) => [...pluggable.filter(feature => features.includes(feature)), ...features.filter(feature => !pluggable.includes(feature))];
/** `0` is nothing, `1` the usual. Always in the same order: the order says nothing. */
const hotplug: Spelling<string[]> = {
  read: value => (value === "0" ? [] : value === "1" ? ["network", "disk", "usb"] : inOrder(list(",").read(value) ?? [])),
  write: features => list(",").write(inOrder(features)) ?? "0",
};

/** What virtual machines and containers have in common. */
export const settings = {
  /** Letters, digits and dashes, with dots in between. */
  name: (kind: Machine["kind"]) => whole(kind === "container" ? "hostname" : "name", "", text),
  /** Markdown. */
  notes: whole("description", "", paragraphs),
  /** `debian`, `l26`, `win11`… A container always has one. */
  system: whole("ostype", "other", text),
  /** Addresses separated by spaces. Empty: the host's. */
  nameserver: whole("nameserver", "", text),
  searchDomain: whole("searchdomain", "", text),
  /** A script of the host run at each step of the machine's life: `local:snippets/hook.sh`. */
  hookScript: whole("hookscript", "", text),
  /** Proxmox may sort them and write them in lower case. */
  tags: whole("tags", [], list(";")),
  startsAtBoot: whole("onboot", false, flag),
  /** Proxmox refuses to delete the machine or its disks. */
  isProtected: whole("protection", false, flag),
  /** Per socket. Nothing: one for a virtual machine, all of them for a container. */
  cores: whole("cores", null, maybeCount),
  /** Share of the processor when everybody wants it, 1 to 10000. Nothing: 100, or 1024 on a host that still uses cgroup v1. */
  processorWeight: whole("cpuunits", null, maybeCount),
  /** How many whole cores it may keep busy. */
  processorLimit: whole("cpulimit", null, limit),
  /** In bytes, 16 MiB at least. */
  memory: main("memory", 512 * mebibyte, mebibytes),
  /** Lowest first when the server starts, last when it stops. */
  startupOrder: main("startup", null, maybeCount),
  /** Seconds before the next machine starts. */
  startupDelay: field("startup", "up", null, maybeCount),
  /** Seconds given to shut down before the power is cut. */
  shutdownDelay: field("startup", "down", null, maybeCount),
};

/** What only virtual machines have. */
export const virtual = {
  sockets: whole("sockets", 1, count),
  /** Weight when the host takes memory back, up to 50000. `0`: it never does from this one. */
  memoryShares: whole("shares", 1000, count),
  /** Of all its cores, how many are plugged in when it starts. Nothing: all of them. */
  pluggedProcessors: whole("vcpus", null, maybeCount),
  /** What the host may squeeze its memory down to, in bytes. Nothing: it always has it all. `0`: no balloon at all. */
  minimumMemory: whole("balloon", null, maybeMebibytes),
  hasNUMA: whole("numa", false, flag),
  /** Identical pages of several machines are kept once. Version 9.1 and later. */
  mergesMemory: whole("allow-ksm", true, flag),
  keepsHugePages: whole("keephugepages", false, flag),
  /** `any`, `2` or `1024` MiB. Empty: ordinary pages. */
  hugePages: whole("hugepages", "", text),
  /** `host`, `x86-64-v2-AES`… */
  processorModel: main("cpu", "kvm64", text),
  /** `+aes`, `-pcid` */
  processorFlags: field("cpu", "flags", [], list(";")),
  /** Hides from the system inside that it runs in a virtual machine. */
  hidesHypervisor: field("cpu", "hidden", false, flag),
  /** The host's threads it may run on: `0,5,8-11`. Empty: any. */
  processorAffinity: whole("affinity", "", text),

  /** `seabios` or `ovmf`. */
  firmware: whole("bios", "seabios", text),
  /** `q35`, `pc-q35-9.0`… Empty: the latest i440fx. */
  chipset: main("machine", "", text),
  /** `intel`, with the q35 chipset only, or `virtio`. Empty: none. */
  virtualIOMMU: field("machine", "viommu", "", text),
  /** `virtio-scsi-single`, `virtio-scsi-pci`, `lsi`, `lsi53c810`, `megasas`, `pvscsi`. */
  diskController: whole("scsihw", "lsi", text),

  /** `std`, `virtio`, `virtio-gl`, `qxl`…, `serial0`…, `none`. */
  display: main("vga", "std", text),
  /** In MiB, 4 to 512. */
  displayMemory: field("vga", "memory", null, maybeCount),
  /** `vnc`. Empty: SPICE's own. */
  displayClipboard: field("vga", "clipboard", "", text),
  sharesFoldersOverSpice: field("spice_enhancements", "foldersharing", false, flag),
  /** `off`, `all`, `filter`. */
  spiceVideoStreaming: field("spice_enhancements", "videostreaming", "off", text),
  /** Empty: that of who is looking. */
  keyboard: whole("keyboard", "", text),
  /** A pointer that follows the mouse in the console. */
  hasTablet: whole("tablet", true, flag),

  hasACPI: whole("acpi", true, flag),
  usesKVM: whole("kvm", true, flag),
  /** Waits for `c` in the monitor. */
  startsFrozen: whole("freeze", false, flag),
  /** Off: it stops instead of rebooting. */
  mayReboot: whole("reboot", true, flag),
  fixesTimeDrift: whole("tdf", false, flag),
  /** Nothing: only for Windows. */
  usesLocalTime: whole("localtime", null, maybeFlag),
  /** `now`, `2006-06-17` or `2006-06-17T16:01:21`. */
  clockStart: whole("startdate", "now", text),
  /** Where its memory goes when it hibernates. Empty: Proxmox chooses. */
  stateStorage: whole("vmstatestorage", "", text),
  /** Raw arguments for KVM. */
  extraArguments: whole("args", "", text),
  /** What can be added while it runs. */
  hotplug: whole("hotplug", ["network", "disk", "usb"], hotplug),

  usesGuestAgent: main("agent", false, flag),
  /** Gives freed space back to the storage after a disk has been moved or the machine migrated. */
  trimsClonedDisks: field("agent", "fstrim_cloned_disks", false, flag),
  /** Under its first name, the only one every version takes. */
  freezesForBackup: field("agent", "freeze-fs-on-backup", true, flag, ["freeze-fs", "guest-fsfreeze"]),
  /** Sets the clock again after a pause or a migration. Version 9.3 and later. */
  setsClockOnResume: field("agent", "sync-time-on-resume", false, flag),
  /** `virtio` or `isa`. */
  guestAgentChannel: field("agent", "type", "virtio", text),

  /** AMD: `std`, `es`, `snp`. Empty: its memory is not encrypted. */
  memoryEncryption: main("amd-sev", "", text),
  allowsMemoryDebugging: field("amd-sev", "no-debug", true, ban),
  allowsMemoryKeySharing: field("amd-sev", "no-key-sharing", true, ban),
  allowsSharedCores: field("amd-sev", "allow-smt", true, flag),
  measuresKernel: field("amd-sev", "kernel-hashes", false, flag),
  /** Intel: `tdx`. Version 9.1 and later. */
  intelMemoryEncryption: main("intel-tdx", "", text),
  provesEncryption: field("intel-tdx", "attestation", true, flag),
  proofServiceID: field("intel-tdx", "vsock-cid", 2, count),
  proofServicePort: field("intel-tdx", "vsock-port", 4050, count),
};

/** What cloud-init tells the system inside when it starts. The addresses are with the network cards. */
const stars = "**********";
/** The stars that stand for a password Proxmox does not tell. It adds a space to those of one that waits for a restart. */
export const isHiddenPassword = (value: string): boolean => value.startsWith(stars) && /^[* ]+$/.test(value);
const hiddenPassword: Spelling<string> = {
  read: value => (isHiddenPassword(value) ? stars : value),
  write: typed => {
    if (typed === stars) return typed;
    // Typing after the stars starts a new one, and they are never sent. Fewer than Proxmox shows: they are being erased.
    const password = typed.startsWith(stars) ? typed.slice(stars.length) : typed;
    return /^\**$/.test(password) ? undefined : password;
  },
};
export const cloudInit = {
  /** Empty: the one of the image. */
  user: whole("ciuser", "", text),
  password: whole("cipassword", "", hiddenPassword),
  /** One per line. */
  keys: whole("sshkeys", "", encoded),
  /** `nocloud`, `configdrive2`, `opennebula`. Empty: depends on the system. */
  format: whole("citype", "", text),
  /** Files that replace what Proxmox would write: `user=local:snippets/user.yaml`. */
  files: whole("cicustom", "", text),
  upgradesAtFirstBoot: whole("ciupgrade", true, flag),
};

/** What only containers have. */
export const container = {
  /** In bytes. */
  swap: whole("swap", 512 * mebibyte, mebibytes),
  /** Root inside is nobody on the host. Settled for good when the container is made: a change is never sent. */
  isUnprivileged: whole("unprivileged", false, flag),
  /** Containers inside the container, Docker for example. */
  allowsNesting: field("features", "nesting", false, flag),
  allowsKeyctl: field("features", "keyctl", false, flag),
  allowsFUSE: field("features", "fuse", false, flag),
  allowsDeviceNodes: field("features", "mknod", false, flag),
  /** Kinds of file systems it may mount itself: `nfs`, `cifs`. Privileged containers only. */
  mountableSystems: field("features", "mount", [], list(";")),
  hasConsole: whole("console", true, flag),
  logsMore: whole("debug", false, flag),
  /** 0 to 6. */
  terminalCount: whole("tty", 2, count),
  /** `tty`, `console` or `shell`. */
  consoleMode: whole("cmode", "tty", text),
  architecture: whole("arch", "amd64", text),
  /** `host`, or `Europe/Paris`. Empty: whatever it has inside. */
  timezone: whole("timezone", "", text),
  /** Version 9.1 and later, like the next one. */
  entryPoint: whole("entrypoint", "/sbin/init", text),
  environment: whole("env", [], variables),
};

/** What can be set on one disk, whose slot is given: `scsi0`, `rootfs`, `mp0`. */
export const disk = {
  /** `none` for an empty drive, `cdrom` for that of the host, or `local-lvm:32` to ask for a new disk of 32 GiB. */
  volume: (slot: string) => main(slot, "", text),
  /** `cdrom` or `disk`. */
  media: (slot: string) => field(slot, "media", "disk", text),
  /** For a new disk. Empty: that of the storage. */
  format: (slot: string) => field(slot, "format", "", text),
  /** An image copied into a new disk, whose size is then asked as `0`. */
  importedImage: (slot: string) => field(slot, "import-from", "", text),
  /** `none`, `writethrough`, `writeback`, `unsafe`, `directsync`. */
  cache: (slot: string) => field(slot, "cache", "none", text),
  /** `io_uring`, `native`, `threads`. Empty: depends on the storage. */
  asynchronousIO: (slot: string) => field(slot, "aio", "", text),
  /** 20 characters at most. */
  serial: (slot: string) => field(slot, "serial", "", encoded),
  /** `0x5000c50015ea71aa`. On every bus but `virtio`. */
  worldWideName: (slot: string) => field(slot, "wwn", "", text),
  vendor: (slot: string) => field(slot, "vendor", "", text),
  product: (slot: string) => field(slot, "product", "", text),
  /** Empty: `enospc`, which stops the machine if the storage is full. */
  writeError: (slot: string) => field(slot, "werror", "", text),
  readError: (slot: string) => field(slot, "rerror", "", text),
  /** The folder it shows up as inside a container. */
  folder: (slot: string) => field(slot, "mp", "", text),
  /** Freed space goes back to the storage. */
  discards: (slot: string) => field(slot, "discard", false, { read: value => value === "on", write: value => (value ? "on" : "ignore") }),
  looksLikeSSD: (slot: string) => field(slot, "ssd", false, flag),
  /** Its own thread on the host. On the `virtio` and `scsi` buses. */
  hasOwnThread: (slot: string) => field(slot, "iothread", false, flag),
  isReadOnly: (slot: string) => field(slot, "ro", false, flag),
  /** The disks of a virtual machine are unless told otherwise, the volumes of a container are not. */
  isBackedUp: (slot: string) => field(slot, "backup", familyOf(slot) !== "mp", flag),
  isReplicated: (slot: string) => field(slot, "replicate", true, flag),
  hasQuotas: (slot: string) => field(slot, "quota", false, flag),
  detectsZeroes: (slot: string) => field(slot, "detect_zeroes", true, flag),
  /** What is written to it is lost when the machine stops. */
  forgetsWrites: (slot: string) => field(slot, "snapshot", false, flag),
  /** The volume exists on every host. */
  isShared: (slot: string) => field(slot, "shared", false, flag),
  /** Takes the owner and the rights of the folder it covers. Version 9.1.6 and later. */
  keepsFolderRights: (slot: string) => field(slot, "keepattrs", false, flag),
  /** Nothing: as the file system wants. */
  hasAccessLists: (slot: string) => field(slot, "acl", null, maybeFlag),
  /** `noatime`, `nodev`, `noexec`, `nosuid`, `discard`, `lazytime`. */
  mountOptions: (slot: string) => field(slot, "mountoptions", [], list(";")),
  /** `u:1000:100000:1`, `g:…`, or `passthrough` alone. Version 9.2 and later. */
  ownerMap: (slot: string) => field(slot, "idmap", [], list(";")),
  /** `mbps_rd` is in megabytes per second, `iops_rd` in operations, counted whole. */
  limit: (slot: string, name: DiskLimit) => field(slot, name, null, name.startsWith("iops") ? wholeLimit : limit),
};
export const diskLimits = ["mbps_rd", "mbps_wr", "mbps_rd_max", "mbps_wr_max", "iops_rd", "iops_wr", "iops_rd_max", "iops_wr_max"] as const;
export type DiskLimit = (typeof diskLimits)[number];

/** What can be set on the devices handed to a machine, whose slot is given: `usb0`, `hostpci0`, `dev0`. */
export const device = {
  /** `046d:c52b`, `1-1.2`, or `spice`. */
  usb: (slot: string) => main(slot, "", text),
  isUSB3: (slot: string) => field(slot, "usb3", false, flag),
  /** `0000:01:00.0`, or `0000:01:00` for all its functions. */
  pci: (slot: string) => main(slot, "", text),
  /** A name given to the device for the whole cluster, instead of the device itself. */
  mapping: (slot: string) => field(slot, "mapping", "", text),
  /** The slice of a graphics card: `nvidia-63`. */
  mediated: (slot: string) => field(slot, "mdev", "", text),
  /** Needs the q35 chipset. */
  isPCIExpress: (slot: string) => field(slot, "pcie", false, flag),
  exposesFirmware: (slot: string) => field(slot, "rombar", true, flag),
  /** The screen of the machine comes out of this card. */
  isMainGraphics: (slot: string) => field(slot, "x-vga", false, flag),
  /** A file of the host that replaces the firmware of the card, in `/usr/share/kvm`. */
  firmwareFile: (slot: string) => field(slot, "romfile", "", text),
  /** What the card claims to be, instead of the truth: `0x10de`. */
  claimedVendor: (slot: string) => field(slot, "vendor-id", "", text),
  claimedDevice: (slot: string) => field(slot, "device-id", "", text),
  claimedSubVendor: (slot: string) => field(slot, "sub-vendor-id", "", text),
  claimedSubDevice: (slot: string) => field(slot, "sub-device-id", "", text),
  /** `socket`, or `/dev/ttyS0` of the host. */
  serialPort: (slot: string) => whole(slot, "", text),
  /** `ich9-intel-hda`, `intel-hda`, `AC97`. Empty: no sound card. */
  soundCard: main("audio0", "", text),
  /** `spice` or `none`. */
  soundOutput: field("audio0", "driver", "spice", text),
  /** `/dev/urandom`, `/dev/random`, `/dev/hwrng`. Empty: no generator. */
  randomSource: main("rng0", "", text),
  /** Bytes it may take each period. Nothing: 1024. `0`: as many as it wants. */
  randomBytes: field("rng0", "max_bytes", null, maybeCount),
  /** Milliseconds. Nothing: 1000. */
  randomPeriod: field("rng0", "period", null, maybeCount),
  /** `i6300esb`, or `ib700`. Empty: no watchdog. */
  watchdogModel: main("watchdog", "", text),
  /** `reset`, `shutdown`, `poweroff`, `pause`, `debug`, `none`. Empty: `reset`. */
  watchdogAction: field("watchdog", "action", "", text),
  /** A folder of the host shared with a virtual machine, by its cluster-wide name. */
  sharedFolder: (slot: string) => main(slot, "", text),
  /** `auto`, `always`, `metadata`, `never`. */
  sharedFolderCache: (slot: string) => field(slot, "cache", "auto", text),
  bypassesCache: (slot: string) => field(slot, "direct-io", false, flag),
  exposesAccessLists: (slot: string) => field(slot, "expose-acl", false, flag),
  exposesAttributes: (slot: string) => field(slot, "expose-xattr", false, flag),
  /** `/dev/dri/renderD128`: a device of the host handed to a container. */
  path: (slot: string) => main(slot, "", text),
  /** `0660` */
  mode: (slot: string) => field(slot, "mode", "", text),
  user: (slot: string) => field(slot, "uid", null, maybeCount),
  group: (slot: string) => field(slot, "gid", null, maybeCount),
  deniesWriting: (slot: string) => field(slot, "deny-write", false, flag),
};

export const firmware = {
  /** `4m` or `2m`. */
  diskSize: field("efidisk0", "efitype", "2m", text),
  /** Secure Boot starts with the keys of Microsoft and of the distributions. Needs `4m`. */
  hasSecureBootKeys: field("efidisk0", "pre-enrolled-keys", false, flag),
  /** `v2.0` or `v1.2`. Settled for good when the module is added. */
  trustedModuleVersion: field("tpmstate0", "version", "v1.2", text),
};

/** The disks and cards it tries, in order: `scsi0`, `net0`. Empty: it tries none. */
export const bootDevices: Setting<string[]> = {
  id: "boot.order", option: "boot",
  read: bootOrder,
  write: (configuration, devices) => {
    const asFound = configuration.withOption("boot", configuration.found.boot);
    // Not removed when it is empty: Proxmox would then try what it usually does.
    return bootOrder(asFound).join() === devices.join() ? asFound : asFound.withOption("boot", devices.length ? `order=${devices.join(";")}` : "");
  },
};

/** Before version 6.3 there was a letter for each kind of device, and it still goes by `cdn` when nothing is written. */
function bootOrder(configuration: Configuration): string[] {
  const fields = Fields.read(configuration.options.boot ?? "cdn"), letters = fields.get("legacy") ?? fields.get();
  if (letters === undefined) return list(";").read(fields.get("order") ?? "") ?? [];
  return [...letters].flatMap(letter => {
    if (letter === "c") return configuration.options.bootdisk && diskIn(configuration, configuration.options.bootdisk) ? [configuration.options.bootdisk] : [];
    if (letter === "d") return disksOf(configuration).filter(disk => disk.use.is === "media" && !isCloudInit(disk)).map(({ slot }) => slot);
    return letter === "n" ? configuration.slots("net") : [];
  });
}

/** What a virtual machine says about itself to the system inside, like the label under a computer. */
export const identityTexts = ["manufacturer", "product", "version", "serial", "sku", "family"] as const;
export type Identity = { uuid: string } & Record<(typeof identityTexts)[number], string>;

const decoded = (value: string) => new TextDecoder().decode(Uint8Array.from(atob(value), letter => letter.charCodeAt(0)));
const coded = (value: string) => btoa(String.fromCharCode(...new TextEncoder().encode(value)));

function readIdentity(fields: Fields): Identity {
  const isCoded = flag.read(fields.get("base64") ?? "") ?? false;
  const say = (name: string) => {
    const value = fields.get(name) ?? "";
    try {
      return isCoded ? decoded(value) : value;
    } catch {
      return value;
    }
  };
  return { uuid: fields.get("uuid") ?? "", manufacturer: say("manufacturer"), product: say("product"), version: say("version"), serial: say("serial"), sku: say("sku"), family: say("family") };
}

/** Encoded like the web interface of Proxmox does: the option itself takes nothing but letters and digits. 512 characters at most. */
export const identity: Setting<Identity> = {
  id: "smbios1", option: "smbios1",
  read: ({ options }) => readIdentity(Fields.read(options.smbios1)),
  write: (configuration, value) => configuration.edit("smbios1", (fields, found) => {
    if (JSON.stringify(value) === JSON.stringify(readIdentity(found))) return found;
    const named = identityTexts.reduce((done, name) => done.with(name, value[name] ? coded(value[name]) : undefined), fields.with("uuid", value.uuid || undefined).with("base64", undefined));
    return identityTexts.some(name => value[name]) ? named.with("base64", "1") : named;
  }),
};
