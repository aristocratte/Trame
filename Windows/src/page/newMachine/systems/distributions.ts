import { type Application, mailGateway } from "./applications.ts";
import { releaseIn } from "./words.ts";

/** The newest on which a system finds its disk and its network by itself. `ordinary`: SATA, and a network card everybody knows. `ancient`: IDE, from before the others. */
export type Hardware = "virtIO" | "ordinary" | "ancient";

/** A system, and the words of a file's name that give it away: all of them are there, and its version comes after the first. @property linuxSince the first version that is Linux, for one that was something else before @property memory in MiB, when it takes more than usual */
export type Distribution = { name: string; words: string[]; guest: string; linuxSince?: number; hardware: Hardware; memory?: number; application?: Application };

/** The most precise first: CentOS Stream is not CentOS. */
const known: Distribution[] = ([
  ["Debian", "debian"],
  ["Ubuntu", "ubuntu"], ["Kubuntu", "kubuntu", { memory: 4096 }], ["Xubuntu", "xubuntu", { memory: 4096 }], ["Lubuntu", "lubuntu"],
  ["Alpine", "alpine"],
  ["Fedora CoreOS", "fedora coreos"], ["Fedora", "fedora"],
  ["Arch Linux", "archlinux"], ["Arch Linux", "arch"],
  ["Rocky Linux", "rockylinux"], ["Rocky Linux", "rocky"],
  ["AlmaLinux", "almalinux"],
  ["CentOS Stream", "centos stream"], ["CentOS", "centos"],
  ["openSUSE Tumbleweed", "opensuse tumbleweed"], ["openSUSE", "opensuse"], ["openSUSE", "leap"],
  ["NixOS", "nixos"], ["Devuan", "devuan"], ["Gentoo", "gentoo"], ["openEuler", "openeuler"],
  ["Kali Linux", "kali"],
  ["Linux Mint", "linuxmint", { memory: 4096 }], ["LMDE", "lmde", { memory: 4096 }],
  ["Pop!_OS", "pop os", { memory: 4096 }], ["Zorin OS", "zorin", { memory: 4096 }], ["elementary OS", "elementaryos", { memory: 4096 }],
  ["Manjaro", "manjaro", { memory: 4096 }], ["EndeavourOS", "endeavouros", { memory: 4096 }], ["CachyOS", "cachyos", { memory: 4096 }],
  ["Bazzite", "bazzite", { memory: 4096 }], ["Nobara", "nobara", { memory: 4096 }], ["MX Linux", "mx", { memory: 4096 }],
  ["Parrot", "parrot", { memory: 4096 }], ["Tails", "tails"], ["Void Linux", "void"], ["Slackware", "slackware64"],
  ["Oracle Linux", "oraclelinux"], ["RHEL", "rhel"],
  ["Proxmox VE", "proxmox ve", { memory: 4096 }],
  ["Proxmox Backup Server", "proxmox backup server"],
  ["Proxmox Datacenter Manager", "proxmox datacenter manager"],
  ["Proxmox Mail Gateway", "proxmox mail gateway", { memory: 4096, application: mailGateway }],
  ["Proxmox Mail Gateway", "proxmox mailgateway", { memory: 4096, application: mailGateway }],
  // Up to 13, it was made of FreeBSD.
  ["TrueNAS", "truenas", { linuxSince: 20, memory: 8192 }],
  ["openmediavault", "openmediavault"], ["YunoHost", "yunohost"], ["Home Assistant", "haos"],
  ["XCP-ng", "xcp ng", { memory: 4096 }], ["Talos", "talos"], ["Flatcar", "flatcar"],
  ["VyOS", "vyos"], ["IPFire", "ipfire"], ["OpenWrt", "openwrt"],
  ["Clonezilla", "clonezilla"], ["GParted", "gparted"], ["SystemRescue", "systemrescue"],
  ["OPNsense", "opnsense", { guest: "other" }],
  ["pfSense", "pfsense", { guest: "other" }], ["Netgate Installer", "netgate", { guest: "other" }],
  ["FreeBSD", "freebsd", { guest: "other" }], ["OpenBSD", "openbsd", { guest: "other" }], ["NetBSD", "netbsd", { guest: "other" }],
  ["VMware ESXi", "vmware vmvisor", { guest: "other", hardware: "ordinary", memory: 8192 }],
  ["Haiku", "haiku", { guest: "other" }], ["ReactOS", "reactos", { guest: "other", hardware: "ordinary" }],
  ["Solaris", "solaris", { guest: "solaris", hardware: "ordinary" }], ["OmniOS", "omnios", { guest: "solaris", hardware: "ordinary" }],
] as [string, string, Partial<Distribution>?][]).map(([name, words, more]) => ({ name, words: words.split(" "), guest: "l26", hardware: "virtIO", ...more }));

/** Those people start from most, first. Proxmox always has them in its catalogue. */
export const usualSystems = ["Debian", "Ubuntu", "Alpine", "Fedora", "Arch Linux"];
/** Where a system goes among others: the best known first. */
export const rankOf = (name: string): number => {
  const usual = usualSystems.indexOf(name), rank = known.findIndex(distribution => distribution.name === name);
  return usual >= 0 ? usual : usualSystems.length + (rank >= 0 ? rank : known.length);
};
export const guestOf = ({ guest, linuxSince }: Distribution, release: string | undefined): string => (linuxSince && release && Number(release.split(".")[0]) < linuxSince ? "other" : guest);

/** Nothing for one nobody here knows. @param file its words, in order */
export function distributionIn(file: string[]): { distribution: Distribution; release: string | undefined } | undefined {
  for (const distribution of known) {
    const [first = "", ...others] = distribution.words, start = others.every(word => file.includes(word)) ? file.findIndex(word => word === first || (word.startsWith(first) && releaseIn(word.slice(first.length)) !== undefined)) : -1;
    // `debian12.iso` is Debian 12 too.
    if (start >= 0) return { distribution, release: [file[start]!.slice(first.length), ...file.slice(start + 1)].map(releaseIn).find(release => release !== undefined) };
  }
  return undefined;
}
