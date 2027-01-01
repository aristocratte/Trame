import * as v from "valibot";
import type { Link } from "../servers/link.ts";
import { text } from "./loose.ts";
import { isAddress } from "./typed.ts";

/** Who a host asks when it looks for a name. @property addresses three at most, in the order they are asked @property domain added to a name without a dot: `lan` */
export type NameServers = { addresses: string[]; domain: string };
/** Tailscale answers itself at that address, and writes the file again whenever it feels like it. */
export const areOfTailscale = ({ addresses }: NameServers): boolean => addresses.includes("100.100.100.100");
const maybe = v.nullish(text, "");
export const readingNameServers = (link: Link, node: string): Promise<NameServers> => link.get(["nodes", node, "dns"], answer => { const { dns1, dns2, dns3, search } = v.parse(v.object({ dns1: maybe, dns2: maybe, dns3: maybe, search: maybe }), answer); return { addresses: [dns1, dns2, dns3].filter(Boolean), domain: search }; });
export const setNameServers = async (link: Link, node: string, { addresses, domain }: NameServers): Promise<void> => void (await link.send("PUT", ["nodes", node, "dns"], { search: domain, ...Object.fromEntries(addresses.slice(0, 3).map((address, index) => [`dns${index + 1}`, address])) }));

/** The file `/etc/hosts`. Goes back with a change, so that Proxmox refuses it if it has been written elsewhere since. */
export type HostsFile = { text: string; digest: string | undefined };
export const readingHostsFile = (link: Link, node: string): Promise<HostsFile> => link.get(["nodes", node, "hosts"], answer => { const { data, digest } = v.parse(v.object({ data: maybe, digest: v.nullish(text) }), answer); return { text: data, digest: digest ?? undefined }; });
/** @param known as it was read before it was changed */
export const writeHostsFile = async (link: Link, node: string, written: string, { digest }: HostsFile): Promise<void> => void (await link.send("POST", ["nodes", node, "hosts"], { data: written.endsWith("\n") ? written : `${written}\n`, ...(digest ? { digest } : {}) }));

const entriesIn = (written: string) => written.split("\n").flatMap((line, index) => { const [address, ...names] = line.trim().split(/\s+/); return !address || address.startsWith("#") ? [] : [{ line: index + 1, address, names }]; });
/** The lines Proxmox would not take, with their number from 1. */
export const faultsInHosts = (written: string): { line: number; is: "notAnAddress" | "notAName" | "nameless"; word: string }[] => entriesIn(written).flatMap(({ line, address, names }) => [
  ...(isAddress(address) ? [] : [{ line, is: "notAnAddress" as const, word: address }]), ...names.filter(name => !/^[a-z0-9.-]+$/i.test(name)).map(word => ({ line, is: "notAName" as const, word })), ...(names.length ? [] : [{ line, is: "nameless" as const, word: "" }]),
]);
/** The address it gives to a name, nothing when it does not say. */
export const addressInHosts = (written: string, name: string): string | undefined => entriesIn(written).find(({ names }) => names.includes(name))?.address;
