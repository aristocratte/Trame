import * as v from "valibot";
import type { Link } from "../servers/link.ts";
import { text } from "./loose.ts";

/** What there is to know about a host, in its owner's words, in Markdown. Goes back with a change, so that Proxmox refuses it if they have been changed since. */
export type HostNotes = { text: string; digest: string | undefined };
const path = (node: string) => ["nodes", node, "config"];
// Proxmox ends them with a new line, which nobody typed.
export const readingHostNotes = (link: Link, node: string): Promise<HostNotes> => link.get(path(node), answer => { const { description, digest } = v.parse(v.object({ description: v.nullish(text, ""), digest: v.nullish(text) }), answer); return { text: description.replace(/\n$/, ""), digest: digest ?? undefined }; });
/** @param known as they were read before they were changed */
export const writeHostNotes = async (link: Link, node: string, notes: string, known: HostNotes): Promise<void> => void (await link.send("PUT", path(node), { ...(notes ? { description: notes } : { delete: "description" }), ...(known.digest ? { digest: known.digest } : {}) }));
