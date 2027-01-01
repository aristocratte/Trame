import { type Application, applicationIn } from "./applications.ts";
import { distributionIn, guestOf, type Hardware } from "./distributions.ts";
import { editionIn, wordsIn } from "./words.ts";

/** What the name of a file says of the system in it: `debian-13-standard_13.6-1_amd64.tar.zst`, `Win11_25H2_French_x64.iso`. */
export type System = {
  /** As people write it: `Rocky Linux`. The name of the file itself when nobody knows it. */
  name: string;
  /** All the file says of its version: `22.04.5`. Nothing when it says nothing. */
  release?: string | undefined;
  /** Which one of the same version: `Serveur`, `GNOME`. */
  edition?: string | undefined;
  /** Of the image rather than of the system, for a template: `13.6`, or the day it was made, `20261105`. */
  image?: string | undefined;
  /** What Proxmox calls it in a virtual machine: `l26`, `win11`. */
  guest: string;
  hardware: Hardware;
  /** In MiB, when it takes more than usual. */
  memory?: number | undefined;
  /** What it is there for, when it comes with something ready to use. */
  application?: Application | undefined;
};
export const plainLinux: System = { name: "Linux", guest: "l26", hardware: "virtIO" };

/** The part of its version that matters: `22.04`. */
export const versionOf = ({ release }: System): string | undefined => release?.split(".").slice(0, 2).join(".");
/** `Debian 13`, `Ubuntu 22.04.5` */
export const titleOf = ({ name, release }: System): string => [name, release].filter(Boolean).join(" ");
export const isWindows = ({ guest }: System): boolean => guest.startsWith("w");

/** From `20260420`: `avr. 2026`. */
function monthIn(image: string | undefined): string | undefined {
  const [, year, month] = image?.match(/^(20\d\d)(0[1-9]|1[0-2])[0-3]\d$/) ?? [];
  return year && new Date(Number(year), Number(month) - 1).toLocaleDateString("fr-FR", { month: "short", year: "numeric" });
}
/** When its image was made. For a system that has no versions, that is what there is to say. */
export const monthOf = ({ image }: System): string | undefined => monthIn(image);
/** What tells it from the others of the same name and version. Nothing when nothing has to. */
export function nuanceOf(system: System, others: System[]): string | undefined {
  const twins = others.filter(other => other.name === system.name && versionOf(other) === versionOf(system)), telling = (["release", "edition", "image"] as const).find(detail => new Set(twins.map(twin => twin[detail])).size > 1);
  const nuance = telling && system[telling];
  return nuance && (monthIn(nuance) ?? nuance);
}
/** Oldest first. */
export const byAge = (one: System, other: System): number => {
  const compare = (a = "", b = "") => a.localeCompare(b, "en", { numeric: true });
  return compare(one.release, other.release) || compare(one.image, other.image);
};

const versionsOfServer: Record<number, number> = { 26_100: 2025, 20_348: 2022, 17_763: 2019, 14_393: 2016 };
const ancient: Record<string, [name: string, release: string, guest: string]> = { xp: ["Windows", "XP", "wxp"], vista: ["Windows", "Vista", "wvista"], 2000: ["Windows", "2000", "w2k"], 2003: ["Windows Server", "2003", "w2k3"], 2008: ["Windows Server", "2008", "w2k8"] };

/** Microsoft has many ways to name Windows: `Win11_25H2_French_x64.iso`, `fr-fr_windows_server_2022_x64_dvd.iso`, or its build and little else. Nothing for anything else. */
function windowsIn(words: string[]): System | undefined {
  const text = words.join(" "), usual = { hardware: "ordinary", memory: 4096 } as const;
  // `virtio-win` holds the drivers.
  if (words.includes("virtio") || !/(^| )(windows|win(srv|server| pro)? ?(server|xp|[0-9]))|x(64|86)fre/.test(text)) return undefined;
  const old = words.map(word => (Object.hasOwn(ancient, word) ? ancient[word] : undefined)).find(Boolean);
  if (old) return { name: old[0], release: old[1], guest: old[2], hardware: "ancient" };
  // `26100.1742.240906-0331.ge_release_svc_refresh_SERVER_EVAL_x64FRE_en-us.iso`
  const build = words.filter(word => word.includes(".")).map(word => Number(word.split(".")[0])).find(build => build >= 10_240 && build < 40_000) ?? 0;
  const edition = words.find(word => /^[0-9]{2}h[12]$/.test(word))?.toUpperCase() ?? (words.includes("ltsc") ? "LTSC" : undefined), isServer = words.includes("server");
  const version = text.match(/win(?:dows)?(?: pro)? ?(11|10|8|7)(?![0-9])/)?.[1] ?? (isServer ? undefined : build >= 22_000 ? "11" : build >= 10_240 ? "10" : undefined);
  if (version) return { name: "Windows", release: version, edition, guest: `win${version}`, ...usual };
  const year = Number(text.match(/20(?:25|22|19|16|12)(?![0-9])/)?.[0]) || versionsOfServer[build];
  if (year) return { name: "Windows Server", release: String(year), guest: year > 2019 ? "win11" : year > 2012 ? "win10" : "win8", ...usual };
  return { name: isServer ? "Windows Server" : "Windows", edition, guest: "win11", ...usual };
}

export function systemIn(file: string): System {
  const { words, image } = wordsIn(file), application = applicationIn(file);
  if (application) return { name: application.name, image, guest: "l26", hardware: "virtIO", memory: application.memory, application };
  const windows = windowsIn(words), found = windows ? undefined : distributionIn(words);
  if (windows) return windows;
  if (!found) return { ...plainLinux, name: file };
  const { distribution, release } = found, edition = editionIn(words);
  return {
    // `12.8` for `12.8.0`: nobody says the last one.
    name: distribution.name, release: release && release.split(".").length > 2 ? release.replace(/\.0$/, "") : release, edition: edition?.title, image, guest: guestOf(distribution, release), hardware: distribution.hardware,
    memory: distribution.memory ?? (edition?.isDesktop ? 4096 : undefined), application: distribution.application,
  };
}
