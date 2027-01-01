import { BadgeCheck, FileText, FolderOpen, Hourglass, KeyRound, Mail, Plus, Trash2 } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { Advanced, AnswerRow, CheckedField, IconButton, NumberField, Pair, Paragraph, Picker, Switch, TextField, Titled } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { Explanation } from "../../design/parts.tsx";
import { type Reading, reading, valueOf } from "../../machines/file.ts";
import { type AccountRequest, mostDomains, newDomain, type Proof, type Provider, readingAuthorities, readingProviders, readingTerms, type Terms, usualAuthority, webProof, writtenSecrets } from "../../proxmox/certificates.ts";
import { attempt, type Link } from "../../servers/link.ts";
import { useHost } from "../host.ts";
import { domainNameFlaw, frenchFirst, hides, isCertificateText, isKeyText, isPlanReady, type Plan, provenByNewDns, usedDrafts, withDomain } from "./order.ts";
import styles from "./system.module.css";
import { mailFlaw } from "./words.ts";

/** What only helps to answer: nothing says so when it does not come. */
function useHelp<Value>(read: (link: Link) => Promise<Value[]>): Value[] {
  const { session: { link } } = useHost(), [found, setFound] = useState<Value[]>([]);
  useEffect(() => void attempt(() => read(link)).then(answer => "value" in answer && setFound(answer.value)), [link]);
  return found;
}

/** Who holds the DNS of a domain, and what lets the server write there. */
function DnsFields({ proof, providers, set }: { proof: Proof; providers: Provider[]; set: (proof: Proof) => void }) {
  const { secrets, delay } = proof, provider = providers.find(({ id }) => id === proof.provider), [written, write] = useState(() => writtenSecrets(secrets));
  const type = (text: string) => { write(text); set({ ...proof, secrets: Object.fromEntries(text.split("\n").filter(line => line.trim()).map(line => { const [name = "", ...value] = line.split("="); return [name.trim(), value.join("=")]; })) }); };
  const change = (id: string, text: string) => { const { [id]: _, ...others } = secrets; set({ ...proof, secrets: text ? { ...others, [id]: text } : others }); };
  return (
    <>
      <Titled title="Qui tient ce DNS"><Picker label="Qui tient ce DNS" value={proof.provider ?? ""} set={id => { write(""); set({ ...proof, provider: id || undefined, secrets: {} }); }} choices={[{ value: "", title: "Choisir" }, ...frenchFirst(providers).map(({ id, name }) => ({ value: id, title: name }))]} width="100%" /></Titled>
      {provider && (provider.secrets.length
        ? provider.secrets.map(({ id, summary }) => <Titled key={id} title={id}><TextField label={id} title={summary} type={hides(id) ? "password" : "text"} autoComplete="new-password" value={secrets[id] ?? ""} set={text => change(id, text)} placeholder={summary} /></Titled>)
        : <Titled title="Ce qu’il demande"><Paragraph label="Ce qu’il demande" isCode rows={3} value={written} set={type} placeholder="CLE=valeur, une par ligne" /></Titled>)}
      {provider && <AnswerRow icon={Hourglass} title="Attendre que le DNS se répande"><NumberField label="Attendre que le DNS se répande" value={delay} set={seconds => set({ ...proof, delay: seconds ?? 30 })} unit="s" max={172_800} canBeEmpty={false} /></AnswerRow>}
    </>
  );
}
/** Changes one that is there. */
export function ProofSheet({ proof: first, close, save }: { proof: Proof; close: () => void; save: (proof: Proof) => void }) {
  const [proof, set] = useState(first), providers = useHelp(readingProviders);
  return <Sheet icon={KeyRound} title={`Accès au DNS ${proof.id}`} confirmation="Enregistrer" isReady={!!proof.provider && Object.keys(proof.secrets).length > 0} width={480} close={close} confirm={() => save(proof)}><DnsFields proof={proof} providers={providers} set={set} /></Sheet>;
}
/** Where an authority writes when something goes wrong. */
export function ContactSheet({ account, close, change }: { account: string; close: () => void; change: (contact: string) => void }) {
  const [contact, set] = useState("");
  return <Sheet icon={Mail} title={`Compte ${account}`} confirmation="Changer" isReady={!!contact && !mailFlaw(contact)} width={440} close={close} confirm={() => change(contact)}><Titled title="Nouvelle adresse électronique"><CheckedField label="Adresse électronique" value={contact} set={text => set(text.trim())} placeholder="moi@example.org" flaw={mailFlaw(contact)} /></Titled></Sheet>;
}

/** What an authority wants, read again when another one is chosen. Nobody has agreed to its terms yet. */
function useTerms(authority: string | undefined): [terms: Reading<Terms>, hasAgreed: boolean, agree: (isSo: boolean) => void] {
  const { session: { link } } = useHost(), [terms, setTerms] = useState<Reading<Terms>>(), [hasAgreed, agree] = useState(false);
  useEffect(() => {
    setTerms(undefined);
    agree(false);
    if (authority === undefined) return;
    let isOver = false;
    // Another one may be on its way, letter by letter.
    const timer = setTimeout(() => void reading(() => readingTerms(link, authority)).then(read => { if (!isOver) setTerms(read); }), authority === usualAuthority ? 0 : 600);
    return () => { isOver = true; clearTimeout(timer); };
  }, [link, authority]);
  return [terms, hasAgreed, agree];
}
/** In the list of the ways to prove a domain, the one that makes a new one. */
const newDns = "";
/** Everything it takes to get a certificate that browsers know, in one window: the domains, how each is proved, and the account it is asked with. */
export function OrderSheet({ plan: first, accounts, proofs, close, send }: { plan: Plan; accounts: string[]; proofs: Proof[]; close: () => void; send: (plan: Plan) => void }) {
  const [plan, set] = useState(first), { order, request } = plan, { domains } = order, providers = useHelp(readingProviders), authorities = useHelp(readingAuthorities), [read, hasAgreed, agree] = useTerms(request?.authority), terms = valueOf(read), drafts = usedDrafts(plan), others = [...proofs.filter(({ provider }) => provider), ...drafts];
  const ask = (news: Partial<AccountRequest>) => set({ ...plan, request: { ...request!, ...news } }), setDomains = (domains: Plan["order"]["domains"]) => set({ ...plan, order: { ...order, domains } }), isKnown = authorities.some(({ address }) => address === request?.authority), isElsewhere = domains.some(({ proof }) => proof !== webProof);
  /** By who holds the DNS, and by its own name when that one holds several. */
  const nameOf = ({ id, provider }: Proof) => (provider ? `Par le DNS, ${providers.find(known => known.id === provider)?.name ?? provider}${others.filter(other => other.provider === provider).length > 1 ? ` (${id})` : ""}` : "Par le DNS");
  const ways = [{ value: webProof, title: "Port 80 ouvert à Internet" }, ...others.map(proof => ({ value: proof.id, title: nameOf(proof) })), { value: newDns, title: "Par un autre DNS…" }];
  return (
    <Sheet icon={BadgeCheck} title="Let’s Encrypt" confirmation="Commander" isReady={isPlanReady(plan, terms, hasAgreed)} width={620} close={close} confirm={() => send(request ? { ...plan, request: { ...request, terms: terms?.address } } : plan)}>
      <Titled title="Domaines, et comment prouver qu’ils sont à vous">
        {domains.map((domain, index) => (
          <div key={index} className={styles.domain}>
            <CheckedField label="Domaine" value={domain.name} set={name => set(withDomain(plan, index, { name: name.trim().toLowerCase() }))} placeholder="pve.example.org" flaw={domainNameFlaw(plan, domain)} />
            <Picker label="Preuve" value={domain.proof} set={proof => set(proof === newDns ? provenByNewDns(plan, index, proofs) : withDomain(plan, index, { proof }))} choices={ways} width="100%" />
            <IconButton icon={Trash2} label="Retirer ce domaine" isFilled={false} disabled={domains.length === 1} onClick={() => setDomains(domains.toSpliced(index, 1))} />
          </div>
        ))}
        {domains.length < mostDomains && <div><Button icon={Plus} onClick={() => setDomains([...domains, newDomain(domains.at(-1)?.proof)])}>Ajouter un domaine</Button></div>}
      </Titled>
      {drafts.map(draft => <DnsFields key={draft.id} proof={draft} providers={providers} set={proof => set({ ...plan, drafts: plan.drafts.map(own => (own.id === draft.id ? proof : own)) })} />)}
      {request ? (
        <>
          <Titled title="Votre adresse électronique, pour être prévenu"><CheckedField label="Adresse électronique" value={request.contact} set={text => ask({ contact: text.trim() })} placeholder="moi@example.org" flaw={mailFlaw(request.contact)} /></Titled>
          {read && "failure" in read && <Explanation>{read.failure}</Explanation>}
          {terms?.address && <AnswerRow icon={FileText} title="J’accepte les conditions"><div style={{ display: "flex", alignItems: "center", gap: 10 }}><Button weight="quiet" onClick={() => void window.trame.openLink(terms.address!).catch(() => undefined)}>Lire</Button><Switch label="J’accepte les conditions" isOn={hasAgreed} set={agree} /></div></AnswerRow>}
          {terms?.wantsCustomer && (
            <Pair>
              <Titled title="Identifiant de client"><TextField label="Identifiant de client" title="EAB Key ID" value={request.customer} set={customer => ask({ customer })} /></Titled>
              <Titled title="Sa clé"><TextField label="Sa clé" title="EAB HMAC key" type="password" autoComplete="new-password" value={request.customerKey} set={customerKey => ask({ customerKey })} /></Titled>
            </Pair>
          )}
        </>
      ) : accounts.length > 1 && <Titled title="Compte"><Picker label="Compte" value={order.account} set={account => set({ ...plan, order: { ...order, account } })} choices={accounts.map(name => ({ value: name, title: name }))} width="100%" /></Titled>}
      {(isElsewhere || request) && (
        <Advanced>
          {request && (
            <Titled title="Autorité">
              <Picker label="Autorité" value={isKnown ? request.authority : ""} set={authority => ask({ authority: authority || "https://" })} choices={[...authorities.map(({ name, address }) => ({ value: address, title: name })), { value: "", title: "Une autre" }]} width="100%" />
              {!isKnown && <TextField label="Adresse de l’autorité" value={request.authority} set={text => ask({ authority: text.trim() })} placeholder="https://acme.example.org/directory" />}
            </Titled>
          )}
          {domains.map((domain, index) => domain.proof !== webProof && <Titled key={index} title={`Preuve de ${domain.name || "ce domaine"} écrite ailleurs`}><TextField label="Alias" value={domain.alias} set={text => set(withDomain(plan, index, { alias: text.trim() }))} placeholder="Dans son propre DNS" /></Titled>)}
        </Advanced>
      )}
      <p style={{ color: "var(--secondary)" }}>Proxmox le renouvellera de lui-même. Trame demandera de reconnaître chaque nouveau certificat, sauf si elle joint le serveur par l’un de ces noms.</p>
    </Sheet>
  );
}

/** A certificate somebody has already, pasted or taken from its files. @param canKeepKey the key that is there can stay when only the certificate is new */
export function OwnCertificateSheet({ chain: firstChain, privateKey, canKeepKey, close, install }: { chain: string; privateKey: string; canKeepKey: boolean; close: () => void; install: (chain: string, key: string) => void }) {
  const [chain, setChain] = useState(firstChain), [key, setKey] = useState(privateKey);
  return (
    <Sheet icon={BadgeCheck} title="Mettre mon certificat" confirmation="Mettre en place" isReady={isCertificateText(chain) && (isKeyText(key) || (!key && canKeepKey))} width={600} close={close} confirm={() => install(chain, key)}>
      <PemField title="Certificat, puis sa chaîne" value={chain} set={setChain} placeholder="-----BEGIN CERTIFICATE-----" flaw={!chain || isCertificateText(chain) ? undefined : "Ce n’est pas un certificat au format PEM"} />
      <PemField title="Clé privée" value={key} set={setKey} placeholder={canKeepKey ? "La même qu’avant" : "-----BEGIN PRIVATE KEY-----"} flaw={!key || isKeyText(key) ? undefined : "Ce n’est pas une clé privée au format PEM, sans mot de passe"} />
      <p style={{ color: "var(--secondary)" }}>Trame demandera aussitôt de reconnaître ce certificat.</p>
    </Sheet>
  );
}
function PemField({ title, value, set, placeholder, flaw }: { title: string; value: string; set: (text: string) => void; placeholder: string; flaw: string | undefined }) {
  const files = useRef<HTMLInputElement>(null);
  // A chain is a few kilobytes: what is larger is something else.
  const take = (file: File | undefined) => { if (file && file.size < 200_000) void file.text().then(set); };
  return (
    <Titled title={title}>
      <div className={styles.pem}>
        <Paragraph label={title} isCode rows={4} value={value} set={set} isRefused={!!flaw} placeholder={placeholder} />
        <IconButton icon={FolderOpen} label="Prendre dans un fichier" onClick={() => files.current?.click()} />
      </div>
      {flaw && <Explanation>{flaw}</Explanation>}
      <input ref={files} type="file" hidden onChange={event => { take(event.target.files?.[0]); event.target.value = ""; }} />
    </Titled>
  );
}
