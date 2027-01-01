import { Key, KeyRound, Layers, ListStart, Lock, Pencil, Plus, RectangleEllipsis, RotateCw, SlidersHorizontal, Trash2, Users } from "lucide-react";
import { type CSSProperties, useEffect, useMemo } from "react";
import { AccessRow, holderTitle } from "../../access/holders.tsx";
import { meaningOf } from "../../access/meaning.ts";
import { hasContents, placeTitle } from "../../access/places.ts";
import { Button } from "../../design/buttons.tsx";
import { Advanced, IconButton, Switch } from "../../design/controls.tsx";
import { fullDay, precise } from "../../design/format.ts";
import { type MenuItem, MoreMenu, NativeMenu } from "../../design/overlays.tsx";
import { Block, Explanation, ListRow, Rows } from "../../design/parts.tsx";
import { TypedNameSheet } from "../../design/TypedNameSheet.tsx";
import { RemoveButton } from "../../firewall/RulesBlock.tsx";
import { spokenList } from "../../firewall/address.ts";
import { failureOf, type Reading, valueOf } from "../../machines/file.ts";
import { RefusalNotice } from "../../machines/marks.tsx";
import { type Account, type Accounts, grantKey, type Grant, isSameHolder, root, type Token, tokenHolder } from "../../proxmox/accounts.ts";
import { isLocked, removeFactor, turnFactor, unlockFactors } from "../../proxmox/factors.ts";
import { removePool } from "../../proxmox/pools.ts";
import { changeRealm, isBuiltIn, isDirectory, newRealm, type RealmDefinition, removeRealm } from "../../proxmox/realms.ts";
import { useStore } from "../../store.ts";
import { counted } from "../../words/french.ts";
import { useHost } from "../host.ts";
import { HostFrame } from "../HostFrame.tsx";
import { AccountsDesk, type Loss } from "./desk.ts";
import { accountDraft, draftOfGrant, factorDraft, grantDraft, tokenDraft } from "./drafts.ts";
import { AccountSheet, PasswordSheet, RecoverySheet, SecretSheet, TokenSheet } from "./PeopleSheets.tsx";
import { FactorSheet, RealmSheet, realmTitle, SyncSheet } from "./RealmSheets.tsx";
import { GrantSheet, GroupSheet, PoolSheet, RoleSheet } from "./RightsSheets.tsx";
import { aboutOf, endWords, enters, factorWords, grantMeaning, isOver, limitOf, realmOf, realmWords, summaryFor, turned } from "./words.ts";

type Props = { desk: AccountsDesk; accounts: Accounts };

/** Who may enter the server, and do what. */
export function AccountsPage() {
  const { session } = useHost(), desk = useMemo(() => new AccountsDesk(session), [session]), state = useStore(desk.accounts.state), { work, refusal } = useStore(desk.around), accounts = desk.accounts.in(state), failure = failureOf(state.reading);
  useEffect(() => {
    // Again when the window comes back in front: somebody may have been added from the browser.
    const load = () => void desk.load();
    load();
    window.addEventListener("focus", load);
    return () => window.removeEventListener("focus", load);
  }, [desk]);
  const sheet = refusal?.sheet;
  return (
    <HostFrame section="accounts" isAboutOne={false} state={work ? { text: `${work}…`, tint: "var(--accent)" } : undefined} commands={accounts && <Button weight="primary" icon={Plus} onClick={() => desk.open({ is: "account", draft: accountDraft() })}>Nouveau compte</Button>}>
      {refusal && <RefusalNotice dismiss={desk.dismiss} action={sheet && <Button onClick={() => { desk.dismiss(); desk.open(sheet); }}>Corriger</Button>}>{refusal.reason}</RefusalNotice>}
      {/* Not being allowed to see who has an account is not the same as nobody having one. */}
      {failure && <Explanation>{failure}</Explanation>}
      {accounts && (
        <>
          <PeopleBlock desk={desk} accounts={accounts} />
          <GrantsBlock desk={desk} accounts={accounts} />
          <GroupsBlock desk={desk} accounts={accounts} />
          <PoolsBlock desk={desk} />
          <FactorsBlock desk={desk} />
          <Advanced>
            <RealmsBlock desk={desk} accounts={accounts} />
            <RolesBlock desk={desk} accounts={accounts} />
          </Advanced>
          <OpenSheet desk={desk} accounts={accounts} />
        </>
      )}
    </HostFrame>
  );
}

function OpenSheet({ desk, accounts }: Props) {
  const { sheet } = useStore(desk.around), { cluster } = useHost(), own = { desk, accounts, close: () => desk.open(undefined) };
  switch (sheet?.is) {
    case undefined: return null;
    case "account": return <AccountSheet {...own} draft={sheet.draft} />;
    case "password": return <PasswordSheet {...own} draft={sheet.user} />;
    case "token": return <TokenSheet {...own} draft={sheet.draft} />;
    case "secret": return <SecretSheet secret={sheet.secret} lost={sheet.lost.map(({ path }) => placeTitle(path, cluster.machines))} close={own.close} />;
    case "grant": return <GrantSheet {...own} draft={sheet.draft} />;
    case "group": return <GroupSheet {...own} draft={sheet.draft} />;
    case "pool": return <PoolSheet {...own} draft={sheet.draft} />;
    case "role": return <RoleSheet {...own} draft={sheet.draft} />;
    case "realm": return <RealmSheet {...own} draft={sheet.draft} />;
    case "sync": return <SyncSheet {...own} draft={sheet.realm} />;
    case "factor": return <FactorSheet {...own} draft={sheet.draft} />;
    case "recovery": return <RecoverySheet codes={sheet.codes} user={sheet.user} close={own.close} />;
    case "loss": return <TypedNameSheet icon={Trash2} title={sheet.loss.title} loss={sheet.loss.consequence} name={sheet.loss.name} confirmation={sheet.loss.confirmation} close={own.close} confirm={sheet.loss.perform} />;
  }
}

/** A command, and under it why it cannot be used. */
const command = (title: string, icon: MenuItem["icon"], choose: () => void, obstacle?: string): MenuItem => ({ title, choose, ...(icon ? { icon } : {}), isOff: !!obstacle, help: obstacle });
/** Whether somebody may enter, changed in one press unless it would shut everybody out. */
const EnterSwitch = ({ isOn, obstacle, turn }: { isOn: boolean; obstacle: string | undefined; turn: (isOn: boolean) => void }) => <span title={obstacle ?? (isOn ? "Peut entrer" : "Ne peut pas entrer")} style={{ margin: "0 8px" }}><Switch label="Peut entrer" isOn={isOn} set={turn} disabled={!!obstacle} /></span>;

/** Everybody who can enter, each with the programs that do it in his name. */
function PeopleBlock({ desk, accounts }: Props) {
  const { users } = accounts;
  return <Block title="Qui peut entrer" count={users.length}><Rows>{users.flatMap(account => [<AccountRow key={account.id} desk={desk} accounts={accounts} account={account} />, ...account.tokens.map(token => <TokenRow key={`${account.id}!${token.name}`} desk={desk} accounts={accounts} account={account} token={token} />)])}</Rows></Block>;
}
const loss = (desk: AccountsDesk, loss: Loss) => desk.open({ is: "loss", loss });

function AccountRow({ desk, accounts, account }: Props & { account: Account }) {
  const { cluster } = useHost(), { pools, realms } = desk.around.get(), { id, tokens } = account, holder = { is: "user" as const, name: id }, isIn = enters(account), obstacle = isIn ? desk.obstacle([{ is: "update", account: turned(account, false) }]) : undefined, realm = valueOf(realms)?.find(realm => realm.id === realmOf(id));
  const remove = () => loss(desk, { title: `Supprimer ${id}`, consequence: `Il n’entrera plus, et ses accès sont perdus.${tokens.length ? ` Ses jetons non plus\u00A0: ${spokenList(tokens.map(({ name }) => name))}.` : ""}`, name: id, confirmation: "Supprimer", perform: () => desk.send([{ is: "remove", user: id }]) });
  return (
    <AccessRow holder={holder} about={aboutOf(account)} meaning={summaryFor(accounts, holder, cluster.machines, valueOf(pools) ?? [])} origin={(account.isOn ? endWords(account.end) : "Éteint") ?? obstacle}>
      <EnterSwitch isOn={isIn} obstacle={obstacle} turn={isOn => desk.send([{ is: "update", account: turned(account, isOn) }])} />
      <MoreMenu label="Autres actions" isFilled={false} families={[[
        command("Modifier…", SlidersHorizontal, () => desk.open({ is: "account", draft: accountDraft(account) })), command("Donner un accès…", KeyRound, () => desk.open({ is: "grant", draft: grantDraft(holder) }), id === root ? "Il peut déjà tout" : undefined),
        command("Nouveau jeton…", Key, () => desk.open({ is: "token", draft: tokenDraft(id) })), command("Mot de passe…", RectangleEllipsis, () => desk.open({ is: "password", user: id }), realm && !isBuiltIn(realm.kind) ? `Il est gardé par ${realm.id}` : undefined),
      ], [{ ...command("Supprimer…", Trash2, remove, desk.obstacle([{ is: "remove", user: id }])), isDangerous: true }]]} />
    </AccessRow>
  );
}

function TokenRow({ desk, accounts, account, token }: Props & { account: Account; token: Token }) {
  const { cluster } = useHost(), pools = valueOf(desk.around.get().pools) ?? [], { name, isUnrestricted, comment, end } = token, holder = tokenHolder(account.id, token), isOwn = isSameHolder(holder, desk.own), isOn = enters(account) && !isOver(end), summary = summaryFor(accounts, holder, cluster.machines, pools);
  // Deleted, renewed or turned off: whoever enters with it is out.
  const obstacle = desk.obstacle([{ is: "removeToken", name, user: account.id }]);
  return (
    <AccessRow
      holder={holder} name={isOwn ? "Trame" : undefined} about={isOwn ? "Cette app, sur cet ordinateur" : comment || "Jeton d’API"} meaning={{ ...summary, detail: isUnrestricted ? `Tout ce que peut ${account.id}` : (summary.detail ?? limitOf(accounts, holder, pools)) }} origin={endWords(end) ?? obstacle} isBelow
    >
      <EnterSwitch isOn={isOn} obstacle={!enters(account) ? `${account.id} n’entre pas` : isOn ? obstacle : undefined} turn={isOn => desk.turn(token, account.id, isOn)} />
      <MoreMenu label="Autres actions" isFilled={false} families={[[
        command("Modifier…", SlidersHorizontal, () => desk.open({ is: "token", draft: tokenDraft(account.id, token) })), command("Donner un accès…", KeyRound, () => desk.open({ is: "grant", draft: grantDraft(holder) }), isUnrestricted ? `Il a déjà tout ce que peut ${account.id}` : undefined),
        command("Nouveau secret…", RotateCw, () => loss(desk, { title: `Nouveau secret pour ${name}`, consequence: "Le programme qui s’en sert n’entrera plus avant d’avoir reçu le nouveau.", name, confirmation: "Remplacer", perform: () => desk.renew(token, account.id) }), obstacle),
      ], [{ ...command("Supprimer…", Trash2, () => loss(desk, { title: `Supprimer le jeton ${name}`, consequence: "Le programme qui s’en sert n’entrera plus. Son secret est perdu pour de bon.", name, confirmation: "Supprimer", perform: () => desk.send([{ is: "removeToken", name, user: account.id }]) }), obstacle), isDangerous: true }]]} />
    </AccessRow>
  );
}

/** A bin, off when somebody would be shut out by it. */
const Bin = ({ obstacle, ...rest }: { obstacle: string | undefined } & Parameters<typeof RemoveButton>[0]) => <span title={obstacle}><RemoveButton {...rest} disabled={!!obstacle} /></span>;

/** All that has been granted on the server, from the whole of it down to one machine. */
function GrantsBlock({ desk, accounts }: Props) {
  const { cluster } = useHost(), { grants } = accounts;
  const row = (grant: Grant) => {
    const { holder, path, role, reachesBelow } = grant, meaning = grantMeaning(accounts, grant), title = isSameHolder(holder, desk.own) ? "Trame" : undefined;
    // What it is about, and nothing under it: only the path says that without a doubt.
    const place = reachesBelow || !hasContents(path) ? placeTitle(path, cluster.machines) : `Seulement ${path}`;
    return (
      <AccessRow key={grantKey(grant)} holder={holder} name={title} meaning={meaning ?? { title: role }} role={meaning && role} origin={place}>
        <IconButton icon={Pencil} label="Changer cet accès" isFilled={false} onClick={() => desk.open({ is: "grant", draft: draftOfGrant(grant) })} />
        <Bin title="Retirer" question={`Retirer cet accès à ${holderTitle(holder)}\u00A0?`} consequence={`${meaning?.title ?? role}\u00A0: ${place}`} obstacle={desk.obstacle([{ is: "revoke", grant }])} perform={() => desk.send([{ is: "revoke", grant }])} />
      </AccessRow>
    );
  };
  return <Block title="Accès donnés" count={grants.length} actions={<Button icon={Plus} onClick={() => desk.open({ is: "grant", draft: grantDraft() })}>Donner un accès</Button>}>{grants.length > 0 && <Rows>{grants.map(row)}</Rows>}</Block>;
}

const AddButton = ({ onClick }: { onClick: () => void }) => <Button icon={Plus} onClick={onClick}>Ajouter</Button>;
/** Accounts put together, so that something can be granted to all of them at once. */
function GroupsBlock({ desk, accounts: { groups, users } }: Props) {
  return (
    <Block title="Groupes" count={groups.length} actions={<AddButton onClick={() => desk.open({ is: "group", draft: { origin: undefined, group: { name: "", comment: "" }, members: [] } })} />}>
      {groups.length > 0 && (
        <div>
          {groups.map(group => {
            const { name, comment } = group, members = users.filter(({ groups }) => groups.includes(name)).map(({ id }) => id);
            return (
              <ListRow key={name} icon={Users} title={name} detail={[members.join(", ") || "Personne", comment].filter(Boolean).join("\u2003")}>
                <IconButton icon={SlidersHorizontal} label={`Modifier ${name}`} onClick={() => desk.open({ is: "group", draft: { origin: group, group, members } })} />
                <Bin question={`Supprimer le groupe ${name}\u00A0?`} consequence="Ses membres perdent les accès donnés au groupe." obstacle={desk.obstacle([{ is: "removeGroup", name }])} perform={() => desk.send([{ is: "removeGroup", name }])} />
              </ListRow>
            );
          })}
        </div>
      )}
    </Block>
  );
}
const unread = (title: string, reading: Reading<unknown>) => failureOf(reading) && <Block title={title}><Explanation>{failureOf(reading)!}</Explanation></Block>;

/** Machines and storages put together, so that something can be granted on all of them at once. */
function PoolsBlock({ desk }: { desk: AccountsDesk }) {
  const { session: { link }, cluster } = useHost(), reading = useStore(desk.around).pools, pools = valueOf(reading);
  if (!pools) return unread("Pools", reading);
  return (
    <Block title="Pools" count={pools.length} actions={<AddButton onClick={() => desk.open({ is: "pool", draft: { origin: undefined, pool: { id: "", comment: "", machines: [], storages: [] } } })} />}>
      {pools.length > 0 && (
        <div>
          {pools.map(pool => (
            <ListRow key={pool.id} icon={Layers} title={pool.id} detail={[[...cluster.machines.filter(({ id }) => pool.machines.includes(id)).map(({ name }) => name), ...pool.storages.map(name => `stockage ${name}`)].join(", ") || "Vide", pool.comment].filter(Boolean).join("\u2003")}>
              <IconButton icon={SlidersHorizontal} label={`Modifier ${pool.id}`} onClick={() => desk.open({ is: "pool", draft: { origin: pool, pool } })} />
              <RemoveButton question={`Supprimer le pool ${pool.id}\u00A0?`} consequence="Ses machines et ses stockages restent. Les accès donnés sur lui sont perdus." perform={() => desk.ask(() => removePool(link, pool))} />
            </ListRow>
          ))}
        </div>
      )}
    </Block>
  );
}

/** Who is asked for something more than a password. */
function FactorsBlock({ desk }: { desk: AccountsDesk }) {
  const { session: { link } } = useHost(), reading = useStore(desk.around).guarded, guarded = valueOf(reading);
  if (!guarded) return unread("Double authentification", reading);
  return (
    <Block title="Double authentification" count={guarded.length} actions={<AddButton onClick={() => desk.open({ is: "factor", draft: factorDraft(root) })} />}>
      {guarded.length > 0 && (
        <div>
          {guarded.flatMap(account => {
            const { user, factors, lockedUntil } = account;
            return [
              isLocked(account) && <ListRow key={`${user} locked`} icon={Lock} tint="var(--warning)" title={`${user} est bloqué`} detail={lockedUntil ? `Trop de codes faux, jusqu’au ${precise(lockedUntil)}` : "Trop de codes faux"}><Button onClick={() => desk.ask(() => unlockFactors(link, user))}>Débloquer</Button></ListRow>,
              ...factors.map(({ id, kind, comment, madeAt, isOn }) => (
                <ListRow key={`${user} ${id}`} icon={factorWords[kind].icon} {...(isOn ? { tint: "var(--good)" } : {})} title={factorWords[kind].title} detail={[user, comment, madeAt && `depuis le ${fullDay(madeAt)}`].filter(Boolean).join("\u2003")}>
                  {/* Proxmox has no switch for the codes on paper. */}
                  {kind !== "recovery" && <span style={{ margin: "0 8px" }}><Switch label="Demandé" isOn={isOn} set={isOn => desk.ask(() => turnFactor(link, user, id, isOn))} /></span>}
                  <RemoveButton title="Retirer" question={`Retirer «\u00A0${factorWords[kind].title}\u00A0» à ${user}\u00A0?`} consequence={factors.length === 1 ? "Son mot de passe suffira pour entrer." : undefined} perform={() => desk.ask(() => removeFactor(link, user, id))} />
                </ListRow>
              )),
            ];
          })}
        </div>
      )}
    </Block>
  );
}

/** Where accounts are kept, and how Proxmox makes sure of who enters. */
function RealmsBlock({ desk, accounts: { users } }: Props) {
  const { session: { link } } = useHost(), reading = useStore(desk.around).realms, realms = valueOf(reading), edit = (origin: RealmDefinition | undefined, realm: RealmDefinition) => desk.open({ is: "realm", draft: { origin, realm, secret: "", isTried: true } });
  if (!realms) return unread("Domaines de connexion", reading);
  const row = (realm: RealmDefinition) => {
    const { id, kind, isDefault } = realm, members = users.filter(user => realmOf(user.id) === id).map(user => user.id), isOwn = !isBuiltIn(kind);
    // The words of the usual two are those of Proxmox, in English.
    const facts = [...(isOwn ? [realmWords[kind].title, realm.server || realm.issuer, realm.comment] : [id]), members.length > 0 && counted(members.length, "compte"), isDefault && "proposé en premier"];
    const remove = () => loss(desk, { title: `Supprimer ${id}`, consequence: members.length ? `Plus aucun de ses comptes n’entrera\u00A0: ${spokenList(members)}.` : "Ses réglages sont perdus.", name: id, confirmation: "Supprimer", perform: () => desk.ask(() => removeRealm(link, id)) });
    return (
      <ListRow key={id} icon={realmWords[kind].icon} title={realmTitle(realm)} detail={facts.filter(Boolean).join("\u2003")}>
        {isDirectory(kind) && <Button onClick={() => desk.open({ is: "sync", realm })}>Synchroniser…</Button>}
        <MoreMenu label="Autres actions" isFilled={false} families={[
          [...(isOwn && kind !== "other" ? [command("Modifier…", SlidersHorizontal, () => edit(realm, realm))] : []), command("Proposer en premier", ListStart, () => desk.ask(() => changeRealm(link, realm, { ...realm, isDefault: true }, { secret: "", isTried: false })), isDefault ? "C’est déjà fait" : undefined)],
          // As if its accounts were gone: none of them enters any more.
          isOwn ? [{ ...command("Supprimer…", Trash2, remove, desk.obstacle(members.map(user => ({ is: "remove", user })))), isDangerous: true }] : [],
        ]} />
      </ListRow>
    );
  };
  return (
    <Block title="Domaines de connexion" count={realms.length} actions={
      <>
        <Button icon={Plus} popoverTarget="add-realm" style={{ anchorName: "--add-realm" } as CSSProperties}>Ajouter</Button>
        <NativeMenu id="add-realm" anchor="--add-realm" families={[(["ldap", "ad", "openid"] as const).map(kind => ({ title: `${realmWords[kind].title}…`, icon: realmWords[kind].icon, choose: () => edit(undefined, newRealm(kind)) }))]} />
      </>
    }><div>{realms.map(row)}</div></Block>
  );
}

/** The roles made here. Those of Proxmox never change: they are where one starts from, and what one chooses among to give an access. */
function RolesBlock({ desk, accounts: { roles, grants } }: Props) {
  const own = roles.filter(({ isBuiltIn }) => !isBuiltIn);
  return (
    <Block title="Rôles" count={own.length} actions={<AddButton onClick={() => desk.open({ is: "role", draft: { origin: undefined, name: "", privileges: [] } })} />}>
      {own.length > 0 && (
        <div>
          {own.map(role => {
            const { name } = role, uses = grants.filter(grant => grant.role === name).length;
            return (
              <ListRow key={name} icon={SlidersHorizontal} title={name} detail={meaningOf(role, roles, "/").detail}>
                <IconButton icon={SlidersHorizontal} label={`Modifier ${name}`} onClick={() => desk.open({ is: "role", draft: { origin: role, name, privileges: role.privileges } })} />
                <Bin question={`Supprimer le rôle ${name}\u00A0?`} consequence={uses ? (uses === 1 ? "Un accès donné avec lui sera perdu." : `${uses} accès donnés avec lui seront perdus.`) : undefined} obstacle={desk.obstacle([{ is: "removeRole", name }])} perform={() => desk.send([{ is: "removeRole", name }])} />
              </ListRow>
            );
          })}
        </div>
      )}
    </Block>
  );
}
