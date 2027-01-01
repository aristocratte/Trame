import { Check, CircleUser, Copy, KeyRound, Key, ListOrdered, RectangleEllipsis } from "lucide-react";
import { useState } from "react";
import { Button, Segments } from "../../design/buttons.tsx";
import { Advanced, CheckedField, FieldGrid, Picker, TextField, Titled, Toggles } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { Explanation } from "../../design/parts.tsx";
import { valueOf } from "../../machines/file.ts";
import { type Accounts, isSameHolder, passwordLengths, type Secret, setPassword, tokenHolder } from "../../proxmox/accounts.ts";
import { isBuiltIn } from "../../proxmox/realms.ts";
import { useHost } from "../host.ts";
import { accountChanges, type AccountDraft, accountFlaw, choosesPassword, isChosen, isNewAccountReady, mailFlaw, needsAccess, tokenChanges, type TokenDraft, tokenFlaw, withToken } from "./drafts.ts";
import { EndField, FirstAccessField, PasswordField, Remark, type SheetProps } from "./fields.tsx";
import { limitOf, realmOf, realmWords } from "./words.ts";

export function AccountSheet({ desk, draft: first, accounts, close }: SheetProps<AccountDraft> & { accounts: Accounts }) {
  const { cluster } = useHost(), [draft, setDraft] = useState(first), { origin, account } = draft, edit = (news: Partial<AccountDraft["account"]>) => setDraft(draft => ({ ...draft, account: { ...draft.account, ...news } })), changes = accountChanges(draft), obstacle = desk.obstacle(changes);
  const name = account.id.slice(0, account.id.lastIndexOf("@")), realm = realmOf(account.id), flaw = mailFlaw(draft), realms = valueOf(desk.around.get().realms)?.map(({ id, kind }) => ({ id, kind })) ?? [{ id: "pve", kind: "pve" as const }, { id: "pam", kind: "pam" as const }];
  const details = (
    <>
      <FieldGrid>
        <Titled title="Prénom"><TextField label="Prénom" value={account.firstName} set={firstName => edit({ firstName })} /></Titled>
        <Titled title="Nom de famille"><TextField label="Nom de famille" value={account.lastName} set={lastName => edit({ lastName })} /></Titled>
        <Titled title="Mail"><CheckedField label="Mail" value={account.mail} set={mail => edit({ mail: mail.trim() })} placeholder="camille@example.com" flaw={flaw} /></Titled>
        <EndField end={account.end} set={end => edit({ end })} />
      </FieldGrid>
      <Titled title="Note"><TextField label="Note" value={account.comment} set={comment => edit({ comment })} /></Titled>
      {accounts.groups.length > 0 && <Titled title="Groupes"><Toggles label="Groupes" choices={accounts.groups.map(({ name }) => ({ value: name, title: name }))} values={account.groups} set={groups => edit({ groups })} /></Titled>}
    </>
  );
  return (
    <Sheet icon={CircleUser} title={origin ? `Modifier ${origin.id}` : "Nouveau compte"} confirmation={origin ? "Enregistrer" : "Créer le compte"} isReady={changes.length > 0 && !obstacle && (!!origin || isNewAccountReady(draft))} width={600} close={close} confirm={() => desk.send(changes, { is: "account", draft })}>
      {origin ? details : (
        <>
          <FieldGrid>
            <Titled title="Nom"><CheckedField label="Nom" value={name} set={name => edit({ id: `${name}@${realm}` })} placeholder="camille" flaw={accountFlaw(draft, accounts)} /></Titled>
            <Titled title="Gardé par">
              {/* Proxmox first: that is where somebody can be added without anything else to do. */}
              <Picker label="Gardé par" value={realm} set={realm => edit({ id: `${name}@${realm}` })} choices={realms.toSorted((a, b) => Number(b.kind === "pve") - Number(a.kind === "pve")).map(({ id, kind }) => ({ value: id, title: isBuiltIn(kind) ? realmWords[kind].title : `${id} (${realmWords[kind].title})` }))} width="100%" />
              {realm === "pam" && <small style={{ color: "var(--secondary)" }}>Il doit déjà exister sous Linux, sur le serveur</small>}
            </Titled>
          </FieldGrid>
          {choosesPassword(draft) && <PasswordField password={draft.password} set={password => setDraft({ ...draft, password })} placeholder="Aucun, seulement des jetons" />}
          <FirstAccessField access={draft.access} set={access => setDraft({ ...draft, access })} machines={cluster.machines} />
          <Advanced isWanted={!!flaw}>{details}</Advanced>
        </>
      )}
      {obstacle && <Explanation>{obstacle}</Explanation>}
    </Sheet>
  );
}

/** Another password for somebody. */
export function PasswordSheet({ desk, draft: user, close }: SheetProps<string>) {
  const { session: { link } } = useHost(), [password, setTyped] = useState("");
  return (
    <Sheet icon={RectangleEllipsis} title={`Mot de passe pour ${user}`} confirmation="Changer" isReady={password.length >= passwordLengths.least} width={460} close={close} confirm={() => desk.ask(() => setPassword(link, user, password), { is: "password", user })}>
      <PasswordField password={password} set={setTyped} />
    </Sheet>
  );
}

export function TokenSheet({ desk, draft: first, accounts, close }: SheetProps<TokenDraft> & { accounts: Accounts }) {
  const { cluster } = useHost(), [draft, setDraft] = useState(first), { user, origin, token, access } = draft, edit = (news: Partial<TokenDraft["token"]>) => setDraft(draft => ({ ...draft, token: { ...draft.token, ...news } })), isNeedy = needsAccess(draft, accounts), changes = tokenChanges(draft), obstacle = desk.obstacle(changes);
  const limit = isNeedy ? limitOf(withToken(draft, accounts), tokenHolder(user, token), valueOf(desk.around.get().pools) ?? []) : undefined, isOwn = !!origin && isSameHolder(tokenHolder(user, origin), desk.own);
  return (
    <Sheet
      icon={Key} title={origin ? `Modifier ${isOwn ? "Trame" : origin.name}` : `Nouveau jeton pour ${user}`} confirmation={origin ? "Enregistrer" : "Créer le jeton"} isReady={!!token.name && (!isNeedy || isChosen(access)) && (!origin || changes.length > 0) && !obstacle} width={600} close={close}
      confirm={() => (origin ? desk.send(changes, { is: "token", draft }) : desk.create(draft))}
    >
      {!origin && <Titled title="Nom"><CheckedField label="Nom" value={token.name} set={name => edit({ name: name.trim() })} placeholder="sauvegarde" flaw={tokenFlaw(draft, accounts)} /></Titled>}
      <Titled title="Droits"><div style={{ display: "flex" }}><Segments label="Droits" choices={[{ value: "given", title: "Ce qu’on lui donne" }, { value: "all", title: `Tout ce que peut ${user}` }]} value={token.isUnrestricted ? "all" : "given"} choose={value => edit({ isUnrestricted: value === "all" })} /></div></Titled>
      {isNeedy && <FirstAccessField access={access} set={access => setDraft({ ...draft, access })} machines={cluster.machines} />}
      {limit && <Remark>{limit}</Remark>}
      <FieldGrid>
        <EndField end={token.end} set={end => edit({ end })} />
        <Titled title="Note"><TextField label="Note" value={token.comment} set={comment => edit({ comment })} placeholder="Le programme qui s’en sert" /></Titled>
      </FieldGrid>
      {obstacle && <Explanation>{obstacle}</Explanation>}
    </Sheet>
  );
}

/** Something to take along, copied in one press. */
function Copied({ text }: { text: string }) {
  const [isCopied, setCopied] = useState(false);
  return (
    <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) auto", gap: 8, alignItems: "start" }}>
      <code style={{ overflowWrap: "anywhere", whiteSpace: "pre-wrap", userSelect: "text", padding: "6px 0" }}>{text}</code>
      <Button icon={isCopied ? Check : Copy} onClick={() => void navigator.clipboard.writeText(text).then(() => setCopied(true))}>{isCopied ? "Copié" : "Copier"}</Button>
    </div>
  );
}
export function SecretSheet({ secret: { id, secret }, lost, close }: { secret: Secret; lost: string[]; close: () => void }) {
  return (
    <Sheet icon={KeyRound} title={`Secret du jeton ${id.split("!").at(-1)}`} acknowledgement="C’est noté" width={520} close={close}>
      <Titled title="Nom complet"><Copied text={id} /></Titled>
      <Titled title="Secret, montré cette seule fois"><Copied text={secret} /></Titled>
      {lost.length > 0 && <Explanation>{`Cet accès n’a pas pu lui être donné\u00A0: ${lost.join(", ")}`}</Explanation>}
    </Sheet>
  );
}
/** The codes to keep on paper. */
export const RecoverySheet = ({ codes, user, close }: { codes: string[]; user: string; close: () => void }) => (
  <Sheet icon={ListOrdered} title={`Codes de secours pour ${user}`} acknowledgement="C’est noté" width={520} close={close}>
    <Titled title="Montrés cette seule fois, chacun ne sert qu’une fois"><Copied text={codes.join("\n")} /></Titled>
  </Sheet>
);
