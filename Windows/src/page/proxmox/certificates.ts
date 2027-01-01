import * as v from "valibot";
import type { Parameters } from "../../bridge.ts";
import type { Link } from "../servers/link.ts";
import { taskIn } from "./calls.ts";
import { Fields } from "./configuration/fields.ts";
import { flag, number, text } from "./loose.ts";

const maybe = v.nullish(text, "");

/** A certificate of a host: what tells a browser, or this app, that it is talking to the right one. @property file `pveproxy-ssl.pem` @property subject who it is for: `aris.lan` @property issuer who vouches for it: `Let's Encrypt` @property names all those it holds for, and addresses @property ends in seconds */
export type Certificate = { file: string; subject: string; issuer: string; names: string[]; ends: number };
/** Put there by somebody, or ordered. Proxmox makes the others for itself. */
export const isOwn = ({ file }: Certificate): boolean => file === "pveproxy-ssl.pem";
/** The one visitors get. The authority signs the others, and is never shown to a visitor. */
export const shownCertificate = (certificates: Certificate[]): Certificate | undefined => certificates.find(isOwn) ?? certificates.find(({ file }) => file !== "pve-root-ca.pem");
/** `/OU=PVE Cluster Node/O=Proxmox Virtual Environment/CN=aris.lan` → `aris.lan` */
function nameIn(subject: string, wanted: string): string {
  const parts = new Map(subject.split("/").filter(part => part.includes("=")).map(part => [part.slice(0, part.indexOf("=")), part.slice(part.indexOf("=") + 1)]));
  return parts.get(wanted) ?? parts.get("CN") ?? subject;
}
export const readingCertificates = (link: Link, node: string): Promise<Certificate[]> => link.get(["nodes", node, "certificates", "info"], answer => v.parse(v.array(v.object({ filename: text, subject: maybe, issuer: maybe, san: v.nullish(v.array(text), []), notafter: number })), answer).map(({ filename, subject, issuer, san, notafter }) => ({ file: filename, subject: nameIn(subject, "CN"), issuer: nameIn(issuer, "O"), names: san, ends: notafter })));
/** Takes the place of the one visitors get. The web interface, and this app with it, lets go for a second. @param chain in PEM, the one of the host first @param key empty to keep the one that is there */
export const installCertificate = async (link: Link, node: string, chain: string, key: string): Promise<void> => void (await link.send("POST", ["nodes", node, "certificates", "custom"], { certificates: chain, force: "1", restart: "1", ...(key ? { key } : {}) }));
/** Visitors get the one Proxmox has made for itself again. */
export const removeCertificate = async (link: Link, node: string): Promise<void> => void (await link.send("DELETE", ["nodes", node, "certificates", "custom"], { restart: "1" }));

// What a host asks an authority for, in the protocol of Let’s Encrypt: ACME. It renews what it gets by itself.

/** @property name `pve.example.com` @property proof how the authority checks that it is ours: the id of a `Proof` @property alias the record of the DNS to write in, when it is not that of the domain */
export type Domain = { name: string; proof: string; alias: string };
/** @property account the name of one at an authority */
export type Order = { account: string; domains: Domain[]; digest: string | undefined };
/** Always there. The authority comes and looks on port 80: it has to be open to the whole Internet. */
export const webProof = "standalone";
/** Proxmox has no room for more. */
export const mostDomains = 6;
export const newDomain = (proof = webProof): Domain => ({ name: "", proof, alias: "" });
const configuration = (node: string) => ["nodes", node, "config"], ranks = Array.from({ length: mostDomains }, (_, index) => index);
export const readingOrder = (link: Link, node: string): Promise<Order> => link.get(configuration(node), answer => {
  const told = v.parse(v.record(v.string(), v.unknown()), answer), general = Fields.read(typeof told.acme === "string" ? told.acme : "");
  return {
    account: general.get("account") ?? "default", digest: typeof told.digest === "string" ? told.digest : undefined,
    domains: [
      // These have no proof of their own: the host answers for them.
      ...(general.get("domains") ?? "").split(";").filter(Boolean).map(name => ({ ...newDomain(), name })),
      ...ranks.flatMap(rank => { const own = told[`acmedomain${rank}`], fields = Fields.read(typeof own === "string" ? own : ""), name = fields.get("domain") ?? fields.get(); return name ? [{ name, proof: fields.get("plugin") ?? webProof, alias: fields.get("alias") ?? "" }] : []; }),
    ],
  };
});
/** Only writes it down: nothing is asked of the authority yet. */
export async function writeOrder(link: Link, node: string, { account, domains, digest }: Order): Promise<void> {
  const gone = ranks.slice(domains.length).map(rank => `acmedomain${rank}`);
  await link.send("PUT", configuration(node), {
    acme: `account=${account}`, ...Object.fromEntries(domains.slice(0, mostDomains).map(({ name, proof, alias }, rank) => [`acmedomain${rank}`, `domain=${name},plugin=${proof}${alias ? `,alias=${alias}` : ""}`])), ...(gone.length ? { delete: gone.join(",") } : {}), ...(digest ? { digest } : {}),
  });
}
const certificate = async (link: Link, node: string, method: "POST" | "PUT" | "DELETE", parameters: Parameters = {}) => taskIn(await link.send(method, ["nodes", node, "certificates", "acme", "certificate"], parameters));
/** The first one, in the place of whatever visitors get now. @returns the task, like those after it */
export const orderCertificate = (link: Link, node: string): Promise<string> => certificate(link, node, "POST", { force: "1" });
/** Before its time, which Proxmox otherwise waits for: thirty days before the end. */
export const renewCertificate = (link: Link, node: string): Promise<string> => certificate(link, node, "PUT", { force: "1" });
/** The authority no longer vouches for it, and visitors get the one Proxmox has made for itself. */
export const revokeCertificate = (link: Link, node: string): Promise<string> => certificate(link, node, "DELETE");

// Who a host is for an authority

const acme = ["cluster", "acme"];
/** Somebody who gives certificates to whoever proves that a domain is theirs. */
export type Authority = { name: string; address: string };
export const usualAuthority = "https://acme-v02.api.letsencrypt.org/directory";
/** Those Proxmox knows by name. Any other can be given by its address. */
export const readingAuthorities = (link: Link): Promise<Authority[]> => link.get([...acme, "directories"], answer => v.parse(v.array(v.object({ name: text, url: text })), answer).map(({ name, url }) => ({ name, address: url })));
/** What an authority wants before it opens an account. @property address where its terms can be read. To send it back is to agree @property wantsCustomer whether it only knows people who already are its customers */
export type Terms = { address: string | undefined; wantsCustomer: boolean };
/** The host asks the authority itself. */
export const readingTerms = (link: Link, authority: string): Promise<Terms> => link.get([...acme, "meta"], answer => { const { termsOfService, externalAccountRequired } = v.parse(v.object({ termsOfService: v.nullish(text), externalAccountRequired: v.nullish(flag, false) }), answer); return { address: termsOfService ?? undefined, wantsCustomer: externalAccountRequired }; }, { directory: authority });
export const readingCertificateAccounts = (link: Link): Promise<string[]> => link.get([...acme, "account"], answer => v.parse(v.array(v.object({ name: text })), answer).map(({ name }) => name));
/** An account to open. @property terms the address of those that were agreed to @property customer what says who a customer is, for the authorities that want one */
export type AccountRequest = { name: string; contact: string; authority: string; terms: string | undefined; customer: string; customerKey: string };
/** @returns the task, like those after it */
export const openCertificateAccount = async (link: Link, { name, contact, authority, terms, customer, customerKey }: AccountRequest): Promise<string> => taskIn(await link.send("POST", [...acme, "account"], { name, contact, directory: authority, ...(terms ? { tos_url: terms } : {}), ...(customer ? { "eab-kid": customer, "eab-hmac-key": customerKey } : {}) }));
export const changeContact = async (link: Link, account: string, contact: string): Promise<string> => taskIn(await link.send("PUT", [...acme, "account", account], { contact }));
/** For good: the authority forgets it. */
export const closeCertificateAccount = async (link: Link, account: string): Promise<string> => taskIn(await link.send("DELETE", [...acme, "account", account]));

// How domains are proved

/** @property id `standalone`, `cloudflare` @property provider who holds the DNS, as `Provider` knows it: `cf`. Nothing when the host answers by itself, on port 80, or as long as it is not chosen @property secrets what lets the host write there: `CF_Token` and its value @property delay seconds, for a DNS that is slow to spread */
export type Proof = { id: string; provider: string | undefined; secrets: Record<string, string>; delay: number };
/** A company that holds DNS records, and what it asks for to let them be written. @property secrets empty when nobody has described them: they are then written by hand */
export type Provider = { id: string; name: string; secrets: { id: string; summary: string }[] };
/** Written in base 64, and given back in one form or the other. */
function secretsIn(data: string): Record<string, string> {
  const plain = (() => { try { const read = atob(data.trim()); return read.includes("=") ? read : data; } catch { return data; } })();
  return Object.fromEntries(plain.split("\n").filter(line => line.includes("=")).map(line => [line.slice(0, line.indexOf("=")), line.slice(line.indexOf("=") + 1)]));
}
export const readingProofs = (link: Link): Promise<Proof[]> => link.get([...acme, "plugins"], answer => v.parse(v.array(v.object({ plugin: text, type: text, api: v.nullish(text), data: maybe, "validation-delay": v.nullish(number, 30) })), answer).map(({ plugin, type, api, data, "validation-delay": delay }) => ({ id: plugin, provider: type === webProof ? undefined : (api ?? undefined), secrets: secretsIn(data), delay })));
export const readingProviders = (link: Link): Promise<Provider[]> => link.get([...acme, "challenge-schema"], answer => v.parse(v.array(v.object({ id: text, name: maybe, type: text, schema: v.nullish(v.object({ fields: v.nullish(v.record(v.string(), v.object({ description: maybe })), {}) })) })), answer).filter(({ type }) => type === "dns").map(({ id, name, schema }) => ({ id, name: name || id, secrets: Object.entries(schema?.fields ?? {}).map(([id, { description }]) => ({ id, summary: description })) })));
/** `CF_Account_ID=…`, a line each. */
export const writtenSecrets = (secrets: Record<string, string>): string => Object.entries(secrets).sort(([a], [b]) => (a < b ? -1 : 1)).map(([name, value]) => `${name}=${value}`).join("\n");
/** @param isNew Proxmox does not write over one that is there unless it is told that it is */
export const saveProof = async (link: Link, { id, provider, secrets, delay }: Proof, isNew: boolean): Promise<void> => void (await link.send(isNew ? "POST" : "PUT", [...acme, "plugins", ...(isNew ? [] : [id])], { ...(isNew ? { id, type: "dns" } : {}), ...(provider ? { api: provider } : {}), data: btoa(String.fromCharCode(...new TextEncoder().encode(writtenSecrets(secrets)))), "validation-delay": String(delay) }));
export const removeProof = async (link: Link, id: string): Promise<void> => void (await link.send("DELETE", [...acme, "plugins", id]));
