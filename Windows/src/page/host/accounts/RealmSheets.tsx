import { BadgeCheck, ListStart, Plug, RefreshCw, ShieldCheck, UserPlus } from "lucide-react";
import { useMemo, useState } from "react";
import { Button, Segments } from "../../design/buttons.tsx";
import { Advanced, AnswerRow, CheckedField, FieldGrid, NumberField, Picker, Switch, TextField, Titled, Toggles } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { Explanation } from "../../design/parts.tsx";
import { qrOf } from "../../design/qr.ts";
import { failureOf, type Reading, reading, valueOf } from "../../machines/file.ts";
import type { Accounts, AccountsChange, Holder } from "../../proxmox/accounts.ts";
import { Fields } from "../../proxmox/configuration/fields.ts";
import { linkOf } from "../../proxmox/factors.ts";
import { addRealm, changeRealm, isBuiltIn, type RealmDefinition, type RealmSync, type Removal, type SyncReport } from "../../proxmox/realms.ts";
import { useHost } from "../host.ts";
import styles from "./accounts.module.css";
import { codeFlaw, type FactorDraft, isRealmReady, issuerFlaw, type RealmDraft, realmFlaw, serverFlaw } from "./drafts.ts";
import type { SheetProps } from "./fields.tsx";
import { realmWords } from "./words.ts";

export function RealmSheet({ desk, draft: first, close }: SheetProps<RealmDraft>) {
  const { session: { link } } = useHost(), [draft, setDraft] = useState(first), { origin, realm, secret, isTried } = draft, { kind, sync } = realm, edit = (news: Partial<RealmDefinition>) => setDraft(draft => ({ ...draft, realm: { ...draft.realm, ...news } })), { title, icon } = realmWords[kind];
  const entry = (title: string, value: string, set: (text: string) => void, placeholder = "", flaw?: string) => <Titled title={title}><CheckedField label={title} value={value} set={set} placeholder={placeholder} flaw={flaw} /></Titled>;
  const ofSync = (title: string, name: Exclude<keyof RealmSync, "scope" | "enablesNew" | "removals">, placeholder = "") => entry(title, sync[name], text => edit({ sync: { ...sync, [name]: text } }), placeholder);
  const secretField = (title: string, none: string, isKept: boolean) => <Titled title={title}><TextField label={title} type="password" autoComplete="new-password" value={secret} set={secret => setDraft({ ...draft, secret })} placeholder={isKept ? "Inchangé" : none} /></Titled>, attributes = Fields.read(sync.attributes);
  return (
    <Sheet
      icon={icon} title={origin ? `Modifier ${origin.id}` : `Nouveau domaine ${title}`} confirmation={origin ? "Enregistrer" : "Ajouter"} isReady={isRealmReady(draft)} width={600} close={close}
      confirm={() => desk.ask(() => (origin ? changeRealm(link, origin, realm, { secret, isTried }) : addRealm(link, realm, { secret, isTried })), { is: "realm", draft })}
    >
      <FieldGrid>
        {!origin && entry("Nom", realm.id, id => edit({ id: id.trim() }), "maison", realmFlaw(draft, valueOf(desk.around.get().realms) ?? []))}
        {kind === "openid" ? (
          <>
            {entry("Adresse du fournisseur", realm.issuer, issuer => edit({ issuer: issuer.trim() }), "https://id.example.com", issuerFlaw(realm.issuer))}
            {entry("Identifiant du client", realm.clientID, clientID => edit({ clientID: clientID.trim() }), "proxmox")}
            {secretField("Secret du client", "Aucun", !!origin)}
          </>
        ) : (
          <>
            {entry("Serveur", realm.server, server => edit({ server: server.trim() }), "ldap.example.com", serverFlaw(realm.server))}
            {kind === "ad" ? entry("Domaine", realm.domain, domain => edit({ domain: domain.trim() }), "maison.lan") : <>{entry("Où sont les personnes", realm.base, base => edit({ base }), "ou=people,dc=example,dc=com")}{entry("Attribut du nom", realm.nameAttribute, nameAttribute => edit({ nameAttribute }), "uid")}</>}
            <Titled title="Chiffrement"><div style={{ display: "flex" }}><Segments label="Chiffrement" choices={[{ value: "ldap", title: "Aucun" }, { value: "ldaps", title: "TLS" }, { value: "ldap+starttls", title: "STARTTLS" }]} value={realm.encryption} choose={encryption => edit({ encryption })} /></div></Titled>
            {entry("Lu avec le compte", realm.reader, reader => edit({ reader }), "Aucun, lecture libre")}
            {secretField("Son mot de passe", "Aucun", !!origin?.reader)}
          </>
        )}
      </FieldGrid>
      <Advanced>
        {kind === "openid" ? (
          <>
            <AnswerRow icon={UserPlus} title="Créer le compte à la première venue, sans aucun droit"><Switch label="Créer le compte" isOn={realm.createsAccounts} set={createsAccounts => edit({ createsAccounts })} /></AnswerRow>
            <FieldGrid>
              {/* Proxmox never lets it change afterwards. */}
              {!origin && <Titled title="Nom du compte tiré de"><Picker label="Nom du compte tiré de" value={realm.nameClaim} set={nameClaim => edit({ nameClaim })} choices={["username", "email", "subject", "upn"].map(name => ({ value: name, title: name }))} width="100%" /></Titled>}
              {entry("Ce qui est demandé (scopes)", realm.scopes, scopes => edit({ scopes }), "email profile")}
            </FieldGrid>
          </>
        ) : (
          <>
            <div>
              <AnswerRow icon={Plug} title="Essayer d’y entrer avant d’enregistrer"><Switch label="Essayer d’y entrer" isOn={isTried} set={isTried => setDraft({ ...draft, isTried })} /></AnswerRow>
              {realm.encryption !== "ldap" && <AnswerRow icon={BadgeCheck} title="Exiger un certificat valable"><Switch label="Exiger un certificat valable" isOn={realm.checksCertificate} set={checksCertificate => edit({ checksCertificate })} /></AnswerRow>}
            </div>
            <FieldGrid>
              {entry("Serveur de secours", realm.fallbackServer, server => edit({ fallbackServer: server.trim() }), "", serverFlaw(realm.fallbackServer))}
              <Titled title="Port"><NumberField label="Port" value={realm.port} set={port => edit({ port })} min={1} max={65_535} placeholder={realm.encryption === "ldaps" ? "636" : "389"} width="100%" /></Titled>
              {ofSync("Personnes à prendre (filtre)", "userFilter", "(objectClass=person)")}
              {ofSync("Groupes à prendre (filtre)", "groupFilter")}
              {ofSync("Classes des personnes", "userClasses", "inetorgperson, person")}
              {ofSync("Classes des groupes", "groupClasses", "groupOfNames, group")}
              {ofSync("Où sont les groupes", "groupBase", "Au même endroit")}
              {ofSync("Attribut du nom des groupes", "groupNameAttribute", "cn")}
              {entry("Attribut du mail", attributes.get("email") ?? "", text => edit({ sync: { ...sync, attributes: attributes.with("email", text || undefined).text } }), "mail")}
            </FieldGrid>
          </>
        )}
        <Titled title="Note"><TextField label="Note" value={realm.comment} set={comment => edit({ comment })} /></Titled>
        <AnswerRow icon={ListStart} title="Proposé en premier"><Switch label="Proposé en premier" isOn={realm.isDefault} set={isDefault => edit({ isDefault })} /></AnswerRow>
      </Advanced>
    </Sheet>
  );
}

const removalWords: Record<Removal, string> = { entry: "Comptes et groupes", acl: "Accès donnés", properties: "Noms et adresses" };
/** Makes accounts and groups of those of a directory. Before anything goes away, one sees what. */
export function SyncSheet({ desk, draft: realm, accounts, close }: SheetProps<RealmDefinition> & { accounts: Accounts }) {
  const [sync, setSync] = useState(realm.sync), /** What it would change, and with which options that was found out. */ [trial, setTrial] = useState<{ sync: RealmSync; isOver: boolean; reading: Reading<SyncReport> }>();
  // Nothing once the options have changed: it would be about something else.
  const current = trial?.sync === sync ? trial : undefined, report = valueOf(current?.reading), failure = failureOf(current?.reading);
  const look = () => {
    setTrial({ sync, isOver: false, reading: undefined });
    void reading(() => desk.report(realm.id, sync, true)).then(reading => setTrial({ sync, isOver: true, reading }));
  };
  // Somebody the server needs may be among those who go.
  const obstacle = report && desk.obstacle(report.removed.flatMap(({ is, name }): AccountsChange[] => (is === "group" ? [{ is: "removeGroup", name }] : accounts.users.some(({ id }) => id === name) ? [{ is: "remove", user: name }] : [])));
  const line = (title: string, holders: Holder[], tint: string) => holders.length > 0 && <div><b style={{ color: tint }}>{title} {holders.length}</b><span>{holders.map(({ name }) => name).join(", ")}</span></div>;
  return (
    <Sheet icon={RefreshCw} title={`Synchroniser ${realm.id}`} confirmation="Synchroniser" isReady={!obstacle && (!sync.removals.length || !!report)} close={close} confirm={() => desk.synchronise(realm, sync)}>
      <Titled title="Quoi"><div style={{ display: "flex" }}><Segments label="Quoi" choices={[{ value: "both", title: "Personnes et groupes" }, { value: "users", title: "Personnes" }, { value: "groups", title: "Groupes" }]} value={sync.scope} choose={scope => setSync({ ...sync, scope })} /></div></Titled>
      <AnswerRow icon={UserPlus} title="Les nouveaux peuvent entrer"><Switch label="Les nouveaux peuvent entrer" isOn={sync.enablesNew} set={enablesNew => setSync({ ...sync, enablesNew })} /></AnswerRow>
      <Titled title="Retirer d’ici ce qui n’est plus dans l’annuaire"><Toggles label="Retirer d’ici ce qui n’est plus dans l’annuaire" choices={(Object.keys(removalWords) as Removal[]).map(name => ({ value: name, title: removalWords[name] }))} values={sync.removals} set={names => setSync({ ...sync, removals: names as Removal[] })} /></Titled>
      <Titled title="Ce qui changera">
        {!current ? <div><Button onClick={look}>Voir d’abord</Button></div> : failure ? <Explanation>{failure}</Explanation> : !report ? <span style={{ color: "var(--secondary)" }}>Lecture de l’annuaire…</span> : (
          <div className={styles.report}>
            {line("Arrivent", report.added, "var(--good)")}{line("Mis à jour", report.updated, "var(--secondary)")}{line("Partent", report.removed, "var(--danger)")}
            {!report.added.length && !report.updated.length && !report.removed.length && "Rien"}
          </div>
        )}
      </Titled>
      {obstacle && <Explanation>{obstacle}</Explanation>}
    </Sheet>
  );
}

/** Dark on white whatever the appearance: that is what telephones read. */
function QRPicture({ text }: { text: string }) {
  const rows = useMemo(() => qrOf(text), [text]), side = rows.length + 8;
  return <svg className={styles.qr} viewBox={`0 0 ${side} ${side}`} shapeRendering="crispEdges" role="img" aria-label="Code à lire avec l’application"><path d={rows.flatMap((row, y) => row.flatMap((isDark, x) => (isDark ? `M${x + 4} ${y + 4}h1v1h-1z` : []))).join("")} /></svg>;
}
/** Asks somebody for something more than his password. */
export function FactorSheet({ desk, draft: first, accounts, close }: SheetProps<FactorDraft> & { accounts: Accounts }) {
  const { session: { server } } = useHost(), [draft, setDraft] = useState(first), { user, kind, seed, name, code } = draft, isCodes = kind === "codes";
  // Proxmox makes them once: the old ones have to go first.
  const hasRecovery = valueOf(desk.around.get().guarded)?.find(account => account.user === user)?.factors.some(({ kind }) => kind === "recovery") ?? false;
  return (
    <Sheet icon={ShieldCheck} title="Double authentification" confirmation={isCodes ? "Ajouter" : "Créer les codes"} isReady={isCodes ? !!code && !codeFlaw(draft) : !hasRecovery} width={520} close={close} confirm={() => desk.add(draft)}>
      <Titled title="Pour"><Picker label="Pour" value={user} set={user => setDraft({ ...draft, user })} choices={accounts.users.map(({ id }) => ({ value: id, title: id }))} width="100%" /></Titled>
      <Titled title="Genre"><div style={{ display: "flex" }}><Segments label="Genre" choices={[{ value: "codes", title: "Codes d’une application" }, { value: "recovery", title: "Codes de secours" }]} value={kind} choose={kind => setDraft({ ...draft, kind })} /></div></Titled>
      {isCodes ? (
        <>
          <div className={styles.seed}>
            <QRPicture text={linkOf(seed, user, server.name)} />
            <div>
              <Titled title="À lire avec l’application, ou à y taper"><code>{seed}</code></Titled>
              <Titled title="Code affiché par l’application"><CheckedField label="Code" value={code} set={code => setDraft({ ...draft, code })} placeholder="123 456" inputMode="numeric" flaw={codeFlaw(draft)} /></Titled>
            </div>
          </div>
          <Titled title="Note"><TextField label="Note" value={name} set={name => setDraft({ ...draft, name })} /></Titled>
        </>
      ) : hasRecovery && <Explanation>{"Il en a déjà\u00A0: retirez-les d’abord"}</Explanation>}
    </Sheet>
  );
}
export const realmTitle = ({ id, kind }: RealmDefinition): string => (isBuiltIn(kind) ? realmWords[kind].title : id);
