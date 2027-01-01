import { CornerDownRight, KeyRound, Layers, SlidersHorizontal, Users } from "lucide-react";
import { useState } from "react";
import { HolderChoice, holderTitle, RoleChoice } from "../../access/holders.tsx";
import { usefulRoles } from "../../access/meaning.ts";
import { allAreas, areaOf, areaTitle, hasContents, originOf, placeTitle, sentence } from "../../access/places.ts";
import { privilegeNamed, privileges } from "../../access/privileges.ts";
import { Button } from "../../design/buttons.tsx";
import { Advanced, AnswerRow, CheckedField, FieldGrid, Picker, Switch, TextField, Titled, Toggles } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { Explanation } from "../../design/parts.tsx";
import { valueOf } from "../../machines/file.ts";
import { type Accounts, administrator, applied, holdersIn, isSameGrant, isSameHolder, tokenHolder } from "../../proxmox/accounts.ts";
import { addPool, changePool } from "../../proxmox/pools.ts";
import { useHost } from "../host.ts";
import { type GrantDraft, grantChanges, type GroupDraft, groupChanges, hiddenBy, type PoolDraft, poolFlaw, roleChange, type RoleDraft, roleFlaw } from "./drafts.ts";
import { Remark, type SheetProps } from "./fields.tsx";
import { grantMeaning, limitOf, nameFlaw } from "./words.ts";

const elsewhere = "another";
/** Gives somebody a role somewhere: who first, then where, then what he will be able to do there. */
export function GrantSheet({ desk, draft: first, accounts, close }: SheetProps<GrantDraft> & { accounts: Accounts }) {
  const { cluster } = useHost(), pools = valueOf(desk.around.get().pools) ?? [], [draft, setDraft] = useState(first), { origin, holder, path, role } = draft, edit = (news: Partial<GrantDraft>) => setDraft(draft => ({ ...draft, ...news }));
  // From what is most often meant to what is seldom touched.
  const places = [...new Set(["/", "/vms", ...cluster.machines.map(({ id }) => `/vms/${id}`), "/storage", ...cluster.storages.map(({ name }) => `/storage/${name}`).sort(), ...pools.map(({ id }) => `/pool/${id}`), ...cluster.nodes.map(({ id }) => `/nodes/${id}`), "/access", "/sdn", "/mapping"])];
  /** A path that is in no list, typed by hand. */
  const [isTyped, setIsTyped] = useState(!places.includes(path)), pathFlaw = isTyped && !/^(\/[\w.-]+)+$/.test(path) ? "Un chemin de Proxmox, comme /sdn/zones/lab" : undefined, changes = grantChanges(draft), obstacle = desk.obstacle(changes), hidden = holder && hiddenBy(draft, accounts);
  const limit = holder && limitOf(changes.reduce(applied, accounts), holder, pools), taken = accounts.grants.filter(grant => holder && isSameHolder(grant.holder, holder) && grant.path === path && !(origin && isSameGrant(grant, origin))).map(({ role }) => role);
  const go = (place: string) => {
    const path = place === elsewhere ? draft.path : place, { main, others } = usefulRoles(accounts.roles, path);
    setIsTyped(place === elsewhere);
    // What it allowed elsewhere may be nothing here.
    edit({ path, role: [...main, ...others].some(({ name }) => name === role) ? role : undefined });
  };
  const unrestricted = accounts.users.flatMap(({ id, tokens }) => tokens.filter(({ isUnrestricted }) => isUnrestricted).map(token => tokenHolder(id, token))), others = holdersIn(accounts).filter(holder => !isSameHolder(holder, administrator) && !unrestricted.some(token => isSameHolder(token, holder)));
  return (
    <Sheet
      icon={KeyRound} title={holder ? `Que pourra faire ${holderTitle(holder)}\u00A0?` : "Donner un accès"} confirmation={origin ? "Changer l’accès" : "Donner l’accès"} isReady={changes.length > 0 && !obstacle && !pathFlaw} width={600} close={close} confirm={() => desk.send(changes, { is: "grant", draft })}
      aside={holder && !origin && <Button weight="quiet" style={{ marginLeft: -12 }} onClick={() => edit({ holder: undefined, role: undefined })}>Choisir quelqu’un d’autre</Button>}
    >
      {!holder ? <HolderChoice holders={others} choose={holder => edit({ holder })} /> : (
        <>
          <Titled title="Où">
            <Picker label="Où" value={isTyped ? elsewhere : path} set={go} choices={[...places.map(path => ({ value: path, title: placeTitle(path, cluster.machines) })), { value: elsewhere, title: "Un autre chemin" }]} width="100%" />
            {isTyped && <CheckedField label="Chemin" value={path} set={path => edit({ path: path.trim() })} placeholder="/sdn/zones/lab" flaw={pathFlaw} />}
          </Titled>
          {hidden && <Remark>{`Remplacera «\u00A0${grantMeaning(accounts, hidden)?.title ?? hidden.role}\u00A0», ${originOf(hidden.path, cluster.machines)}`}</Remark>}
          {limit && <Remark>{limit}</Remark>}
          <Titled title="Quoi"><RoleChoice roles={accounts.roles} taken={taken} path={path} value={role} set={role => edit({ role })} /></Titled>
          {hasContents(path) && <Advanced><AnswerRow icon={CornerDownRight} title="Aussi sur ce qu’il contient"><Switch label="Aussi sur ce qu’il contient" isOn={draft.reachesBelow} set={reachesBelow => edit({ reachesBelow })} /></AnswerRow></Advanced>}
          {obstacle && <Explanation>{obstacle}</Explanation>}
        </>
      )}
    </Sheet>
  );
}

export function GroupSheet({ desk, draft: first, accounts, close }: SheetProps<GroupDraft> & { accounts: Accounts }) {
  const [draft, setDraft] = useState(first), { origin, group, members } = draft, edit = (news: Partial<GroupDraft["group"]>) => setDraft({ ...draft, group: { ...group, ...news } }), changes = groupChanges(draft, accounts), obstacle = desk.obstacle(changes);
  return (
    <Sheet icon={Users} title={origin ? `Modifier ${origin.name}` : "Nouveau groupe"} confirmation={origin ? "Enregistrer" : "Créer le groupe"} isReady={!!group.name && changes.length > 0 && !obstacle} close={close} confirm={() => desk.send(changes, { is: "group", draft })}>
      {!origin && <Titled title="Nom"><CheckedField label="Nom" value={group.name} set={name => edit({ name: name.trim() })} placeholder="famille" flaw={nameFlaw(group.name, accounts.groups.map(({ name }) => name))} /></Titled>}
      <Titled title="Membres"><Toggles label="Membres" choices={accounts.users.map(({ id }) => ({ value: id, title: id }))} values={members} set={members => setDraft({ ...draft, members })} /></Titled>
      <Titled title="Note"><TextField label="Note" value={group.comment} set={comment => edit({ comment })} /></Titled>
      {obstacle && <Explanation>{obstacle}</Explanation>}
    </Sheet>
  );
}

export function PoolSheet({ desk, draft: first, close }: SheetProps<PoolDraft>) {
  const { session: { link }, cluster } = useHost(), pools = valueOf(desk.around.get().pools) ?? [], [draft, setDraft] = useState(first), { origin, pool } = draft, edit = (news: Partial<PoolDraft["pool"]>) => setDraft({ ...draft, pool: { ...pool, ...news } }), isChanged = JSON.stringify(pool) !== JSON.stringify(origin);
  /** A machine is in one pool at most: chosen here, it leaves the other. */
  const homeOf = (id: number) => pools.find(other => other.id !== origin?.id && other.machines.includes(id))?.id;
  return (
    <Sheet icon={Layers} title={origin ? `Modifier ${origin.id}` : "Nouveau pool"} confirmation={origin ? "Enregistrer" : "Créer le pool"} isReady={!!pool.id && isChanged} close={close} confirm={() => desk.ask(() => (origin ? changePool(link, origin, pool) : addPool(link, pool)), { is: "pool", draft })}>
      {!origin && <Titled title="Nom"><CheckedField label="Nom" value={pool.id} set={id => edit({ id: id.trim() })} placeholder="lab" flaw={poolFlaw(draft, pools)} /></Titled>}
      <Titled title="Machines"><Toggles label="Machines" choices={cluster.machines.map(({ id, name }) => ({ value: String(id), title: homeOf(id) ? `${name} (dans ${homeOf(id)})` : name }))} values={pool.machines.map(String)} set={ids => edit({ machines: ids.map(Number).sort((a, b) => a - b) })} /></Titled>
      <Titled title="Stockages"><Toggles label="Stockages" choices={[...new Set(cluster.storages.map(({ name }) => name))].sort().map(name => ({ value: name, title: name }))} values={pool.storages} set={storages => edit({ storages: storages.toSorted() })} /></Titled>
      <Titled title="Note"><TextField label="Note" value={pool.comment} set={comment => edit({ comment })} /></Titled>
    </Sheet>
  );
}

export function RoleSheet({ desk, draft: first, accounts: { roles }, close }: SheetProps<RoleDraft> & { accounts: Accounts }) {
  const [draft, setDraft] = useState(first), { origin, name, privileges: chosen } = draft, /** The role a new one was started from. */ [model, setModel] = useState(""), change = roleChange(draft), obstacle = desk.obstacle([change]);
  // The one that has them all says which there are.
  const all = roles.reduce<string[]>((most, { privileges }) => (privileges.length > most.length ? privileges : most), []), order = new Map(privileges.map(({ name }, rank) => [name, rank])), isSame = origin && new Set(chosen).symmetricDifference(new Set(origin.privileges)).size === 0;
  const choices = (title: string, among: string[]) => among.length > 0 && <Titled key={title} title={title}><Toggles label={title} choices={among.toSorted((a, b) => (order.get(a) ?? 999) - (order.get(b) ?? 999) || (a < b ? -1 : 1)).map(name => ({ value: name, title: sentence(privilegeNamed(name).words) }))} values={chosen} set={names => setDraft({ ...draft, privileges: [...chosen.filter(name => !among.includes(name)), ...names.filter(name => among.includes(name))] })} /></Titled>;
  return (
    <Sheet icon={SlidersHorizontal} title={origin ? `Modifier ${origin.name}` : "Nouveau rôle"} confirmation={origin ? "Enregistrer" : "Créer le rôle"} isReady={!!name && chosen.length > 0 && !isSame && !obstacle} width={680} close={close} confirm={() => desk.send([change], { is: "role", draft })}>
      {!origin && (
        <FieldGrid>
          <Titled title="Nom"><CheckedField label="Nom" value={name} set={name => setDraft({ ...draft, name: name.trim() })} placeholder="Sauvegardes" flaw={roleFlaw(draft, roles)} /></Titled>
          <Titled title="Partir de"><Picker label="Partir de" value={model} set={model => { setModel(model); setDraft({ ...draft, privileges: roles.find(({ name }) => name === model)?.privileges ?? [] }); }} choices={[{ value: "", title: "Rien" }, ...roles.map(({ name }) => ({ value: name, title: name }))]} width="100%" /></Titled>
        </FieldGrid>
      )}
      {obstacle && <Explanation>{obstacle}</Explanation>}
      {allAreas.map(area => choices(areaTitle(area), all.filter(name => areaOf(name) === area)))}
      {choices("Accès", all.filter(name => !areaOf(name)))}
    </Sheet>
  );
}
