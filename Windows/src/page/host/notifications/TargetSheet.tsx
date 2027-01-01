import { Braces, TextAlignStart } from "lucide-react";
import { useState } from "react";
import { Button, Segments } from "../../design/buttons.tsx";
import { Advanced, AnswerRow, CheckedField, ChoiceCards, FieldGrid, NumberField, Paragraph, Switch, TextField, Titled, Toggles } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { Explanation, IconTile } from "../../design/parts.tsx";
import type { Account } from "../../proxmox/accounts.ts";
import { type Route, type Smtp, usualPorts } from "../../proxmox/notifications.ts";
import { failedBackup, filled, methods, type Recipe, TemplateFlaw, type Webhook } from "../../proxmox/webhook.ts";
import { channels, channelsOf, mailOf, titleOf } from "./channels.ts";
import type { Content, NotificationsDesk } from "./desk.ts";
import { addressesFlaw, addressFlaw, formOf, headerFlaw, isKept, isTargetFilled, nameOfTarget, openedByHand, promptFor, providerOf, recipeIn, secretFlaw, starts, type TargetDraft, targetNameFlaw, templateWords, withForm, withMail, withRecipe, withSmtp, writtenFrom } from "./drafts.ts";
import styles from "./notifications.module.css";
import { Pairs } from "./Pairs.tsx";

type Props = { draft: TargetDraft; set: (draft: TargetDraft) => void };
const typing = ({ draft, set }: Props, name: string) => ({ value: formOf(draft).typed[name] ?? "", set: (text: string) => set(withForm(draft, { typed: { ...formOf(draft).typed, [name]: text } })) });
const hidden = { type: "password", autoComplete: "new-password" };

/** Everything about one destination. A new one only needs what its service gives. */
export function TargetSheet({ desk, content: { plan, accounts }, draft: first, close }: { desk: NotificationsDesk; content: Content; draft: TargetDraft; close: () => void }) {
  const [draft, set] = useState(first), { origin, channel } = draft, { route } = formOf(draft), recipe = recipeIn(draft), { icon, usualName } = channels[channel], own = { draft, set }, isMail = !!mailOf(route);
  /** Where the example comes from. */
  const host = plan.values.find(({ field }) => field === "hostname")?.value ?? "pve";
  return (
    <Sheet icon={icon} title={origin ? `Modifier ${titleOf(origin)}` : "Nouvelle destination"} confirmation={origin ? "Enregistrer" : "Ajouter et essayer"} isReady={isTargetFilled(draft)} width={720} close={close} confirm={() => void desk.save(draft, plan)}>
      {!origin && <Titled title="Par"><ChoiceCards label="Par" value={channel} set={channel => set({ ...draft, channel })} cards={channelsOf(plan).map(name => { const { icon: Icon, title, help } = channels[name]; return { value: name, title, help, picture: <Icon size={26} strokeWidth={1.5} /> }; })} /></Titled>}
      <FieldGrid>
        <Titled title="Nom"><CheckedField label="Nom" value={nameOfTarget(draft)} set={name => set({ ...draft, name })} placeholder={usualName} flaw={targetNameFlaw(draft, plan)} /></Titled>
        {route.is === "mail" && <><Recipients {...own} /><AccountsField {...own} accounts={accounts} /></>}
        {route.is === "smtp" && <SmtpFields {...own} smtp={route.smtp} />}
        {route.is === "gotify" && (
          <>
            <Titled title="Serveur Gotify"><CheckedField label="Serveur Gotify" value={route.server} set={server => set(withForm(draft, { route: { is: "gotify", server: server.trim() } }))} placeholder="https://gotify.example.org" flaw={addressFlaw(route.server)} /></Titled>
            <Titled title="Jeton de l’application"><TextField label="Jeton de l’application" title="Dans Gotify&nbsp;: Apps, Create Application" {...hidden} {...typing(own, "token")} placeholder={promptFor(draft, "token", "AbCdEf123456789")} /></Titled>
          </>
        )}
        {recipe && <RecipeFields {...own} recipe={recipe} />}
        {route.is === "webhook" && !recipe && <Titled title="Méthode"><div style={{ display: "flex" }}><Segments label="Méthode" choices={methods.map(method => ({ value: method, title: method.toUpperCase() }))} value={route.webhook.method} choose={method => set(withForm(draft, { route: { is: "webhook", webhook: { ...route.webhook, method } } }))} /></div></Titled>}
      </FieldGrid>
      {route.is === "webhook" && !recipe && <WebhookContent {...own} webhook={route.webhook} />}
      {!origin && <Titled title="Y envoyer"><div style={{ display: "flex" }}><Segments label="Y envoyer" choices={(Object.keys(starts) as (keyof typeof starts)[]).map(start => ({ value: start, title: starts[start] }))} value={draft.start} choose={start => set({ ...draft, start })} /></div></Titled>}
      {recipe && <Titled title="Ce qui arrivera"><Bubble recipe={recipe} host={host} /></Titled>}
      {route.is === "webhook" && !recipe && <Titled title="Ce qui partira pour une sauvegarde ratée"><WebhookPreview webhook={route.webhook} host={host} /></Titled>}
      {(recipe || isMail) && <Advanced>{recipe ? <RecipeOptions {...own} recipe={recipe} /> : <MailOptions {...own} route={route} accounts={accounts} />}</Advanced>}
    </Sheet>
  );
}

/** What a service gives, that has to be typed once. */
function RecipeFields({ recipe, ...own }: Props & { recipe: Recipe }) {
  const field = (name: string, title: string, example: string, help?: string) => { const { value, set } = typing(own, name); return <Titled title={title}><CheckedField label={title} title={help} {...(name === "topic" ? {} : hidden)} value={value} set={text => set(text.trim())} placeholder={promptFor(own.draft, name, example)} flaw={secretFlaw(recipe, name, value)} /></Titled>; };
  switch (recipe.service) {
    // In plain sight: it is typed again on the phone.
    case "ntfy": return field("topic", "Sujet, à suivre dans l’app ntfy", "proxmox-x7k2m9pq");
    case "discord": return field("token", "Adresse du webhook", "https://discord.com/api/webhooks/…", "Dans Discord\u00A0: Modifier le salon, Intégrations, Webhooks");
    case "slack": return field("token", "Adresse du webhook", "https://hooks.slack.com/services/…", "Dans Slack\u00A0: une app avec « Incoming Webhooks »");
    case "telegram": return <>{field("token", "Jeton du bot", "123456789:AAF…", "Donné par @BotFather")}{field("chat", "Conversation", "123456789", "Votre numéro, donné par @userinfobot, ou celui d’un groupe")}</>;
  }
}
function RecipeOptions({ recipe, ...own }: Props & { recipe: Recipe }) {
  const { draft, set } = own, token = typing(own, "token");
  return (
    <>
      {recipe.service === "ntfy" && (
        <FieldGrid>
          <Titled title="Serveur ntfy"><CheckedField label="Serveur ntfy" value={recipe.server} set={server => set(withRecipe(draft, { ...recipe, server: server.trim() }))} placeholder="https://ntfy.sh" flaw={addressFlaw(recipe.server)} /></Titled>
          {/* The header that carries it is only there when there is one. */}
          <Titled title="Jeton d’accès"><CheckedField label="Jeton d’accès" {...hidden} value={token.value} set={text => set(withForm(withRecipe(draft, { ...recipe, hasToken: !!text || isKept(draft, "token") }), { typed: { ...formOf(draft).typed, token: text } }))} placeholder={recipe.hasToken ? promptFor(draft, "token", "") : "Aucun"} flaw={secretFlaw(recipe, "token", token.value)} /></Titled>
        </FieldGrid>
      )}
      <div>
        <AnswerRow icon={TextAlignStart} title="Avec le détail de ce qui s’est passé"><Switch label="Avec le détail" isOn={recipe.hasDetails} set={hasDetails => set(withRecipe(draft, { ...recipe, hasDetails }))} /></AnswerRow>
        <AnswerRow icon={Braces} title="Écrire la requête soi-même"><Button onClick={() => set(openedByHand(draft))}>Ouvrir</Button></AnswerRow>
      </div>
    </>
  );
}
/** What a ready-made webhook makes of a backup that failed, as the phone shows it. */
function Bubble({ recipe, host }: { recipe: Recipe; host: string }) {
  const { title, message } = failedBackup("web", host), isInFile = recipe.service === "discord" || recipe.service === "telegram";
  return <div className={styles.bubble}><IconTile icon={channels[recipe.service].icon} tint="var(--accent)" /><div><b>{title}</b>{recipe.hasDetails && <pre>{isInFile ? "proxmox.txt" : message}</pre>}</div></div>;
}

const isJSON = ({ headers }: Webhook) => headers.some(({ name, value }) => name.toLowerCase() === "content-type" && value.includes("json"));
/** One more value at the end of the body: under its own name when that is an object in JSON. */
function withPiece(webhook: Webhook, value: string): Webhook {
  const { body } = webhook, before = body.trimEnd();
  if (!isJSON(webhook) || !before.endsWith("}")) return { ...webhook, body: `${body}{{ ${value} }}` };
  const inside = before.slice(0, -1).trimEnd();
  return { ...webhook, body: `${inside}${inside.endsWith("{") ? "" : ","}\n  "${value.split(".").at(-1)}": "{{ ${value === "title" || value === "message" ? `escape ${value}` : value} }}"\n}` };
}
/** One that is written by hand: its address, and what goes with it. */
function WebhookContent({ webhook, ...own }: Props & { webhook: Webhook }) {
  const { draft, set } = own, { headers, secrets } = webhook, { typed } = formOf(draft), change = (news: Partial<Webhook>, next = typed) => set(withForm(draft, { route: { is: "webhook", webhook: { ...webhook, ...news } }, typed: next })), header = (index: number, news: Partial<(typeof headers)[number]>) => change({ headers: headers.with(index, { ...headers[index]!, ...news }) });
  // What a notification holds, by the names Proxmox gives it.
  const pieces = [["Titre", "title"], ["Message", "message"], ["Gravité", "severity"], ["Date", "timestamp"], ["Genre", "fields.type"], ["Serveur", "fields.hostname"], ...secrets.map(name => [`Secret ${name}`, `secrets.${name}`])];
  const addSecret = () => { let rank = 1; while (secrets.includes(rank > 1 ? `token${rank}` : "token")) rank += 1; change({ secrets: [...secrets, rank > 1 ? `token${rank}` : "token"] }); };
  /** What was typed for it goes along. */
  const rename = (index: number, text: string) => { const { [secrets[index]!]: value = "", ...others } = typed, name = text.replace(/[^\w-]/g, ""); change({ secrets: secrets.with(index, name) }, secrets.includes(name) ? { ...others, ...(name in typed ? { [name]: typed[name]! } : {}) } : { ...others, [name]: value }); };
  return (
    <>
      <Titled title="Adresse"><CheckedField label="Adresse" value={webhook.address} set={address => change({ address })} placeholder="https://example.org/hooks/{{ secrets.token }}" flaw={addressFlaw(webhook.address)} /></Titled>
      <Pairs title="En-têtes" addition="Ajouter un en-tête" items={headers} add={() => change({ headers: [...headers, { name: "", value: "" }] })} remove={index => change({ headers: headers.toSpliced(index, 1) })} row={({ name, value }, index) => (
        <>
          <CheckedField label="Nom" value={name} set={name => header(index, { name })} placeholder="Content-Type" flaw={headerFlaw(name)} />
          <TextField label="Valeur" value={value} set={value => header(index, { value })} placeholder="application/json" />
        </>
      )} />
      <Titled title="Contenu">
        <Paragraph label="Contenu" isCode rows={Math.min(12, Math.max(3, webhook.body.split("\n").length))} value={webhook.body} set={body => change({ body })} placeholder="{{ message }}" />
        <div className={styles.pieces}>{pieces.map(([title, value]) => <Button key={value} title={`{{ ${value} }}`} onClick={() => change(withPiece(webhook, value!))}>{title}</Button>)}</div>
      </Titled>
      <Pairs title="Secrets" addition="Ajouter un secret" items={secrets} add={addSecret} remove={index => { const { [secrets[index]!]: _, ...others } = typed; change({ secrets: secrets.toSpliced(index, 1) }, others); }} row={(name, index) => (
        <>
          <TextField label="Nom" value={name} set={text => rename(index, text)} placeholder="token" />
          <TextField label="Valeur" {...hidden} {...typing(own, name)} placeholder={promptFor(draft, name, "")} />
        </>
      )} />
    </>
  );
}
/** What it would send, or what keeps it from leaving. */
function WebhookPreview({ webhook, host }: { webhook: Webhook; host: string }) {
  const tried = (): Webhook | TemplateFlaw => { try { return filled(webhook, failedBackup("web", host)); } catch (error) { if (error instanceof TemplateFlaw) return error; throw error; } }, sent = tried(), isWrong = (text: string) => { try { JSON.parse(text); return false; } catch { return true; } };
  if (sent instanceof TemplateFlaw) return <Explanation>{templateWords(sent)}</Explanation>;
  return (
    <>
      <pre className={styles.request}>{[`${sent.method.toUpperCase()} ${sent.address}`, ...sent.headers.map(({ name, value }) => `${name}: ${value}`), ...(sent.body ? ["", sent.body] : [])].join("\n")}</pre>
      {isJSON(sent) && isWrong(sent.body) && <Explanation>{"Ce contenu n’est pas du JSON\u00A0: il manque sans doute une virgule ou un guillemet"}</Explanation>}
    </>
  );
}

function Recipients({ draft, set }: Props) {
  const { recipients } = formOf(draft);
  return <Titled title="Envoyer à"><CheckedField label="Envoyer à" value={recipients} set={recipients => set(withForm(draft, { recipients }))} placeholder="moi@example.org" flaw={addressesFlaw(recipients)} /></Titled>;
}
/** The accounts of the server that have an address. */
function AccountsField({ draft, set, accounts }: Props & { accounts: Account[] }) {
  const chosen = mailOf(formOf(draft).route)?.accounts ?? [], all = [...new Set([...accounts.filter(({ mail }) => mail).map(({ id }) => id), ...chosen])];
  return all.length > 0 && <Titled title="Et aux comptes"><Toggles label="Et aux comptes" choices={all.map(id => ({ value: id, title: id }))} values={chosen} set={accounts => set(withMail(draft, { accounts }))} /></Titled>;
}
const ServerField = ({ draft, set, smtp }: Props & { smtp: Smtp }) => <Titled title="Serveur d’envoi (SMTP)"><TextField label="Serveur d’envoi" value={smtp.server} set={server => set(withSmtp(draft, { server: server.trim() }))} placeholder="smtp.example.org" /></Titled>;
/** One's own address and its password: the rest follows for the usual providers. */
function SmtpFields({ smtp, ...own }: Props & { smtp: Smtp }) {
  const { draft, set } = own, { sender } = smtp.mail, provider = providerOf(sender), isOwn = provider?.wantsOwnPassword;
  return (
    <>
      <Titled title="Votre adresse"><CheckedField label="Votre adresse" value={sender} set={address => set(writtenFrom(draft, address.trim()))} placeholder="moi@example.org" flaw={addressesFlaw(sender, true)} /></Titled>
      <Titled title={isOwn ? "Mot de passe d’application" : "Mot de passe"}><TextField label="Mot de passe" title={isOwn ? "Votre fournisseur refuse le mot de passe habituel\u00A0: il en crée un pour cet usage, dans la sécurité du compte" : undefined} {...hidden} {...typing(own, "password")} placeholder={promptFor(draft, "password", "")} /></Titled>
      <Recipients {...own} />
      {/* Asked for when nobody can guess it, with the options otherwise. */}
      {!provider && <ServerField {...own} smtp={smtp} />}
    </>
  );
}
function MailOptions({ route, accounts, ...own }: Props & { route: Route; accounts: Account[] }) {
  const { draft, set } = own, mail = mailOf(route);
  return (
    <FieldGrid>
      {route.is === "smtp" ? (
        <>
          {providerOf(route.smtp.mail.sender) && <ServerField {...own} smtp={route.smtp} />}
          <Titled title="Identifiant"><TextField label="Identifiant" value={route.smtp.user} set={user => set(withSmtp(draft, { user }))} placeholder="Aucun" /></Titled>
          <Titled title="Chiffrement"><div style={{ display: "flex" }}><Segments label="Chiffrement" choices={[{ value: "tls", title: "TLS" }, { value: "starttls", title: "STARTTLS" }, { value: "insecure", title: "Aucun" }]} value={route.smtp.encryption} choose={encryption => set(withSmtp(draft, { encryption }))} /></div></Titled>
          <Titled title="Port"><NumberField label="Port" value={route.smtp.port} set={port => set(withSmtp(draft, { port }))} min={1} max={65_535} placeholder={String(usualPorts[route.smtp.encryption])} width="100%" /></Titled>
          <AccountsField {...own} accounts={accounts} />
        </>
      ) : <Titled title="De"><TextField label="De" value={mail?.sender ?? ""} set={sender => set(withMail(draft, { sender }))} placeholder="Comme le serveur" /></Titled>}
      <Titled title="Nom de l’expéditeur"><TextField label="Nom de l’expéditeur" value={mail?.author ?? ""} set={author => set(withMail(draft, { author }))} placeholder="Proxmox VE" /></Titled>
    </FieldGrid>
  );
}
