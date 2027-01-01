/** `x86_64` is two words. */
const architectures = new Set(["amd64", "x64", "x86", "64", "64bit", "i386", "i686", "arm64", "aarch64"]);

/** The words of a file's name, in lower case, without what it runs on. @property image `13.6` in `debian-13-standard_13.6-1_amd64.tar.zst`: Proxmox ends the names of its templates with their own version */
export function wordsIn(file: string): { words: string[]; image: string | undefined } {
  // `package_version_architecture`: only the first is about the system.
  const [, name = file, image] = file.match(/^([^_]+)_([0-9][0-9.]*)[^_]*_[a-z0-9]+\.tar\..+$/) ?? [];
  // `DVD-1` is the first disc, not the first version. And a dot only holds figures together.
  const words = name.toLowerCase().replace(/(dvd|cd|disc)-[0-9]/g, "$1").match(/v?[0-9]+(?:\.[0-9]+)+[a-z0-9]*|[a-z0-9]+/g) ?? [];
  return { words: words.filter(word => !architectures.has(word)), image };
}
/** `22.04.5`, `8.0` for `8.0u3`, `25.05` for `25.05.806192`. Nothing for a date, the number of a build, or `25h2`. */
export function releaseIn(word: string): string | undefined {
  const parts: string[] = [];
  for (const part of word.replace(/^v/, "").split(".")) {
    const figures = part.match(/^\d*/)![0];
    if (!figures || figures.length > 4 || (figures.length !== part.length && !parts.length)) break;
    parts.push(figures);
    if (figures.length < part.length) break;
  }
  return parts.length ? parts.join(".") : undefined;
}

/** What a file says beyond the system and its version. What is installed matters more than how: `Fedora-KDE-Live` is KDE. @property isDesktop windows and a browser take their share of memory */
const editions = ([["GNOME", "gnome", true], ["KDE", "kde plasma plasma6", true], ["Xfce", "xfce", true], ["Cinnamon", "cinnamon", true], ["MATE", "mate", true], ["LXQt", "lxqt", true], ["Bureau", "desktop workstation", true], ["Serveur", "server"], ["Minimal", "minimal"], ["Virt", "virt"], ["Extended", "extended"], ["Everything", "everything"], ["OpenRC", "openrc"], ["DVD", "dvd dvd1"], ["Réseau", "netinst netinstall netboot boot bootonly"]] as [string, string, boolean?][]).map(([title, words, isDesktop = false]) => ({ title, words: words.split(" "), isDesktop }));
export const editionIn = (words: string[]) => editions.find(edition => edition.words.some(word => words.includes(word)));
