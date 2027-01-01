import { type AccountRequest, type Certificate, type Domain, newDomain, type Order, type Proof, type Provider, type Terms, usualAuthority, webProof } from "../../proxmox/certificates.ts";
import { isHostName } from "../../proxmox/typed.ts";
import { mailFlaw } from "./words.ts";

/** All that is known of the certificates of a host. */
export type Standing = { certificates: Certificate[]; order: Order; accounts: string[]; proofs: Proof[] };
/** A certificate about to be ordered: for which domains, by whom, and what has to be made first. @property request the account to open, nothing when one that exists will do @property drafts new ways into a DNS */
export type Plan = { order: Order; request: AccountRequest | undefined; drafts: Proof[] };

/** As far as it is known, with an empty line to start from. */
export const planFrom = ({ order, accounts }: Standing): Plan => ({
  order: { ...order, domains: order.domains.length ? order.domains : [newDomain()], account: accounts.includes(order.account) ? order.account : (accounts[0] ?? order.account) },
  request: accounts.length ? undefined : { name: "default", contact: "", authority: usualAuthority, terms: undefined, customer: "", customerKey: "" }, drafts: [],
});
export const withDomain = (plan: Plan, index: number, news: Partial<Domain>): Plan => ({ ...plan, order: { ...plan.order, domains: plan.order.domains.with(index, { ...plan.order.domains[index]!, ...news }) } });
/** Those that prove one of the domains. */
export const usedDrafts = ({ order, drafts }: Plan): Proof[] => drafts.filter(({ id }) => order.domains.some(({ proof }) => proof === id));

/** `*.example.org` is all of them at once, which only the DNS can prove. */
export function domainNameFlaw({ order }: Plan, { name: typed, proof }: Domain): string | undefined {
  const name = typed.replace(/^\*\./, "");
  if (!typed) return undefined;
  if (!isHostName(name) || !name.includes(".")) return "Un nom complet, comme pve.example.org";
  if (["lan", "local", "home", "internal", "arpa"].includes(name.split(".").at(-1)!)) return "Un nom que tout Internet connaît\u00A0: celui-ci ne vaut que chez vous";
  if (name !== typed && proof === webProof) return "Seul le DNS peut prouver une étoile";
  return order.domains.filter(({ name }) => name === typed).length > 1 ? "Il y est déjà" : undefined;
}
/** Whatever is missing keeps it from being sent. @param terms of the authority, nothing as long as they have not been read */
export function isPlanReady(plan: Plan, terms: Terms | undefined, hasAgreed: boolean): boolean {
  const { order: { domains }, request } = plan;
  if (!domains.length || !domains.every(domain => domain.name && !domainNameFlaw(plan, domain)) || !usedDrafts(plan).every(({ provider, secrets }) => provider && Object.values(secrets).some(Boolean))) return false;
  return !request || (!!request.contact && !mailFlaw(request.contact) && !!terms && (!terms.address || hasAgreed) && (!terms.wantsCustomer || (!!request.customer && !!request.customerKey)));
}
const firstFree = (names: Iterable<string>, taken: Set<string>): string | undefined => { for (const name of names) if (!taken.has(name)) return name; return undefined; };
const numbered = (name: string, join = "") => [name, ...Array.from({ length: 98 }, (_, index) => `${name}${join}${index + 2}`)];
/** Goes through a DNS that is not known yet for one domain. */
export function provenByNewDns(plan: Plan, index: number, known: Proof[]): Plan {
  const id = firstFree(numbered("dns"), new Set([...known, ...plan.drafts].map(({ id }) => id))) ?? "dns";
  return withDomain({ ...plan, drafts: [...plan.drafts, { id, provider: undefined, secrets: {}, delay: 30 }] }, index, { proof: id });
}
/** With each new way into a DNS called after who holds it: `ovh`. */
export function named(plan: Plan, known: Proof[]): Plan {
  const taken = new Set(known.map(({ id }) => id)), names = new Map<string, string>();
  const drafts = usedDrafts(plan).map(draft => {
    // A name starts with a letter there.
    const id = firstFree(numbered((draft.provider ?? draft.id).replace(/^(?=\d)/, "dns-"), "-"), taken) ?? draft.id;
    taken.add(id);
    names.set(draft.id, id);
    return { ...draft, id };
  });
  return { ...plan, drafts, order: { ...plan.order, domains: plan.order.domains.map(domain => ({ ...domain, proof: names.get(domain.proof) ?? domain.proof })) } };
}
/** What was made before it failed is there, and need not be made again. Its file may have been written since it was read. */
export function leftOf({ order, request, drafts }: Plan, { accounts, proofs, order: { digest } }: Standing): Plan {
  const isOpen = request && accounts.includes(request.name);
  return { request: isOpen ? undefined : request, drafts: drafts.filter(({ id }) => !proofs.some(proof => proof.id === id)), order: { ...order, digest, account: isOpen ? request.name : order.account } };
}

/** An address or a name is easier to check when it can be read. */
export const hides = (secret: string): boolean => /key|token|secret|pass|pw|_a[ks]$|_ck$/i.test(secret);
const usualProviders = ["ovh", "cf", "gandi_livedns", "infomaniak", "ionos", "scaleway", "duckdns", "desec"];
/** Those people have most often around here, then all of them. */
export const frenchFirst = (providers: Provider[]): Provider[] => [...usualProviders.flatMap(id => providers.filter(provider => provider.id === id)), ...providers.filter(({ id }) => !usualProviders.includes(id)).sort((a, b) => a.name.localeCompare(b.name, "fr"))];

// Blocks of base 64 between two lines that say what they are: PEM.

export const isCertificateText = (text: string): boolean => /-----BEGIN CERTIFICATE-----[A-Za-z0-9+/=\s]+-----END CERTIFICATE-----/.test(text);
/** Proxmox could not open one behind a password. */
export const isKeyText = (text: string): boolean => /-----BEGIN ((RSA|EC) )?PRIVATE KEY-----[A-Za-z0-9+/=\s]+-----END ((RSA|EC) )?PRIVATE KEY-----/.test(text);
