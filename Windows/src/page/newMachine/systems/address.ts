import type { Reading } from "../../machines/file.ts";
import { isInstaller, remoteFile, type RemoteFile } from "../../proxmox/storages.ts";
import { attempt } from "../../servers/link.ts";
import { explain } from "../../servers/refusal.ts";

/** Where an installer is on the web, as somebody has pasted it. Nothing for what leads nowhere: half an address, or something else. */
export function installerAddress(typed: string): string | undefined {
  const text = typed.trim(), whole = text.includes("://") ? text : `https://${text}`;
  // Proxmox only knows `http` and `https` in lower case, which is how a URL is written again.
  const url = URL.parse(whole);
  return url && /^https?:$/.test(url.protocol) && url.hostname.includes(".") && url.pathname.length > 1 && !/\s/.test(text) ? url.href : undefined;
}
export function addressFlaw(typed: string): string | undefined {
  if (!typed.trim() || installerAddress(typed)) return undefined;
  const isElsewhere = /^\s*(magnet:|(?!https?:\/\/)[a-z]+:\/\/)/i.test(typed);
  return isElsewhere ? "Le serveur ne télécharge que par http ou https" : "L’adresse complète du fichier, jusqu’à .iso";
}

/** What the host finds there: a file it can fetch, or why it cannot, in words that help. */
export async function readInstaller(address: string, ask: (address: string) => Promise<RemoteFile>): Promise<NonNullable<Reading<RemoteFile>>> {
  const answer = await attempt(() => ask(address)), { hostname, pathname } = new URL(address), parts = pathname.split("/").filter(Boolean).map(decodeURIComponent), last = parts.at(-1) ?? "";
  let file: RemoteFile;
  if ("value" in answer) file = answer.value;
  else {
    const message = "message" in answer.refusal ? answer.refusal.message : "";
    // Some sites only answer to those who fetch.
    if (!/'(405|501)\b/.test(message)) return { failure: wordsFor(message, hostname) ?? explain(answer.refusal) };
    file = remoteFile(address, last);
  }
  if (isInstaller(file)) return { value: file };
  // `…/clonezilla.iso/download`
  const named = parts.map(part => remoteFile(address, part, file.size)).findLast(isInstaller);
  return named ? { value: named } : { failure: file.name.includes(".") ? `${file.name} n’est pas un installeur\u00A0: il faut un fichier .iso ou .img` : "Cette adresse mène à une page, pas à un fichier .iso ou .img" };
}
/** Proxmox repeats what it was told: `invalid server response: '404 Not Found'` */
function wordsFor(message: string, site: string): string | undefined {
  const [, status, words = ""] = message.match(/'([0-9]{3}) (.*)'/) ?? [];
  if (!status) return undefined;
  if (status === "404" || status === "410") return "Il n’y a rien à cette adresse";
  if (status === "401" || status === "403") return `${site} refuse de donner ce fichier`;
  return status === "500" && words.startsWith("Can't") ? `Le serveur n’arrive pas à joindre ${site}` : `${site} répond «\u00A0${status} ${words}\u00A0»`;
}
