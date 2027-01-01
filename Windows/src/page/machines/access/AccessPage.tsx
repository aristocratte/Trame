import { KeyRound, Pencil, Plus, UserPlus, UserX } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import { AccessRow, holderTitle, HolderChoice, RoleChoice } from "../../access/holders.tsx";
import { type Meaning, meaningOf } from "../../access/meaning.ts";
import { originOf, sentence } from "../../access/places.ts";
import { Button } from "../../design/buttons.tsx";
import { IconButton } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { Block, Empty, Explanation, Rows } from "../../design/parts.tsx";
import { RemoveButton } from "../../firewall/RulesBlock.tsx";
import { type Accounts, accountOf, administrator, changeAccounts, type Grant, grantKey, grantsOn, type Holder, holdersIn, isSameGrant, isSameHolder, machinePath, readingDirectory } from "../../proxmox/accounts.ts";
import type { Machine } from "../../proxmox/cluster.ts";
import { ServerValue } from "../../servers/value.ts";
import { useStore } from "../../store.ts";
import { useMachine } from "../context.ts";
import { failureOf, type Reading, reading, valueOf } from "../file.ts";
import { RefusalNotice } from "../marks.tsx";

type Change = { is: "give" | "revoke"; grant: Grant };
const isOwn = ({ path }: Grant, machine: Machine) => path === machinePath(machine);

/** What a change makes of them. What is given on the machine replaces what the same holder gets from the machines or from the server above it, but not what a pool gives. */
export function grantsAfter(grants: Grant[], { is, grant }: Change, machine: Machine): Grant[] {
  // What it was hiding only shows once the server has been read again.
  if (is === "revoke") return grants.filter(other => !isSameGrant(other, grant));
  const own = [...grants.filter(other => isOwn(other, machine) && !isSameGrant(other, grant)), grant], above = grants.filter(other => !isOwn(other, machine) && (!isSameHolder(other.holder, grant.holder) || other.path.startsWith("/pool")));
  // In the order the server gives them, so that nothing moves once it has answered.
  return [...own.sort((a, b) => a.holder.name.localeCompare(b.holder.name, "fr", { numeric: true }) || a.role.localeCompare(b.role, "fr", { numeric: true })), ...above];
}

/** Who can do what on the machine. */
export function AccessPage() {
  const { session: { link }, machine, open } = useMachine(), [directory, setDirectory] = useState<Reading<Accounts>>(), [giving, give] = useState<{ replaced?: Grant }>();
  const desk = useMemo(() => new ServerValue<Grant[], Change>({ read: () => grantsOn(link, machine), send: change => changeAccounts(link, change), apply: (grants, change) => grantsAfter(grants, change, machine) }), [link, machine.id]);
  const state = useStore(desk.state), grants = desk.in(state), roles = valueOf(directory)?.roles ?? [], failure = failureOf(state.reading), others = valueOf(directory) && holdersIn(valueOf(directory)!).filter(holder => !isSameHolder(holder, administrator));
  useEffect(() => {
    // Again when the window comes back in front: somebody may have been added from the browser.
    const load = () => void (desk.load(), reading(() => readingDirectory(link)).then(setDirectory));
    load();
    window.addEventListener("focus", load);
    return () => window.removeEventListener("focus", load);
  }, [desk]);
  // Nothing when the account may not read the roles.
  const meaning = (name: string): Meaning | undefined => { const role = roles.find(role => role.name === name); return role && meaningOf(role, roles); };
  const giveButton = <Button weight="primary" icon={Plus} onClick={() => give({})}>Donner un accès</Button>;
  // Not being allowed to see who has access is not the same as nobody having any.
  if (failure) return <Block title="Qui a accès"><Explanation>{failure}</Explanation></Block>;
  return grants && (
    <>
      {state.refusal && <RefusalNotice dismiss={() => desk.dismissRefusal()}>{state.refusal.reason}</RefusalNotice>}
      <Block title="Qui a accès" count={grants.length + 1} actions={grants.length > 0 && giveButton}>
        <Rows>
          {/* Never written anywhere, and always true. */}
          <AccessRow holder={administrator} meaning={{ title: "Tout contrôler", detail: "Tout, y compris donner des accès", share: 1 }} />
          {grants.map(grant => {
            const words = meaning(grant.role);
            return (
              <AccessRow key={grantKey(grant)} holder={grant.holder} meaning={words ?? { title: grant.role }} role={words && grant.role} origin={isOwn(grant, machine) ? undefined : sentence(originOf(grant.path))}>
                {isOwn(grant, machine) && <><IconButton icon={Pencil} label="Changer le rôle" isFilled={false} disabled={!roles.length} onClick={() => give({ replaced: grant })} /><RemoveButton title="Retirer" icon={UserX} question={`Retirer cet accès à ${holderTitle(grant.holder)}\u00A0?`} consequence={words?.detail} perform={() => void desk.ask([{ is: "revoke", grant }])} /></>}
              </AccessRow>
            );
          })}
        </Rows>
        {!grants.length && (others?.length === 0
          ? <Empty icon={UserPlus} text="Personne d’autre n’a de compte sur ce serveur"><Button weight="primary" onClick={() => open({ is: "host", section: "accounts" })}>Ouvrir les comptes</Button></Empty>
          : <Empty icon={UserPlus} text={`Personne d’autre n’a accès à ${machine.name}`}>{giveButton}</Empty>)}
      </Block>
      {giving && <GiveSheet machine={machine} grants={grants} replaced={giving.replaced} directory={directory} holders={others ?? []} close={() => give(undefined)} ask={changes => void desk.ask(changes)} />}
    </>
  );
}

/** Gives somebody a role on the machine: who first, then what they will be able to do. @param replaced the one whose role changes, nothing to give a new one */
function GiveSheet({ machine, grants, replaced, directory, holders, close, ask }: { machine: Machine; grants: Grant[]; replaced: Grant | undefined; directory: Reading<Accounts>; holders: Holder[]; close: () => void; ask: (changes: Change[]) => void }) {
  const [holder, setHolder] = useState(replaced?.holder), [role, setRole] = useState(replaced?.role), path = machinePath(machine), accounts = valueOf(directory), failure = failureOf(directory), roles = accounts?.roles ?? [];
  const theirs = grants.filter(grant => holder && isSameHolder(grant.holder, holder)), taken = theirs.filter(grant => isOwn(grant, machine) && !(replaced && isSameGrant(grant, replaced))).map(({ role }) => role);
  // What a role given here would hide: what they have on all machines or on the server. What a pool gives adds up.
  const hidden = theirs.find(grant => !isOwn(grant, machine) && !grant.path.startsWith("/pool")), hiddenRole = hidden && roles.find(({ name }) => name === hidden.role), account = holder?.is === "token" ? accountOf(holder) : undefined;
  const isUseless = accounts?.users.some(({ id, tokens }) => id === account && tokens.some(({ name, isUnrestricted }) => isUnrestricted && holder && name === holderTitle(holder)));
  const remark = hidden ? `Remplacera «\u00A0${hiddenRole ? meaningOf(hiddenRole, roles).title : hidden.role}\u00A0», ${originOf(hidden.path)}` : isUseless ? `Sans effet\u00A0: ce jeton a déjà tous les droits de ${account}` : undefined;
  const confirm = () => {
    if (!holder || !role) return;
    const next = { is: "give" as const, grant: { path, holder, role, reachesBelow: true } };
    // Gives the new one before taking the old one back, so that there is no moment without either.
    ask(replaced ? [next, { is: "revoke", grant: replaced }] : [next]);
  };
  return (
    <Sheet
      icon={KeyRound} title={holder ? `Que pourra faire ${holderTitle(holder)}\u00A0?` : `Donner un accès à ${machine.name}`} confirmation={replaced ? "Changer le rôle" : "Donner l’accès"} isReady={!!holder && !!role && role !== replaced?.role} close={close} confirm={confirm}
      aside={holder && !replaced && <Button weight="quiet" style={{ marginLeft: -12 }} onClick={() => { setHolder(undefined); setRole(undefined); }}>Choisir quelqu’un d’autre</Button>}
    >
      {failure ? <Explanation>{failure}</Explanation> : !accounts ? null : !holder ? <HolderChoice holders={holders} choose={setHolder} /> : <>{remark && <p style={{ color: "var(--warning)" }}>{remark}</p>}<RoleChoice roles={roles} taken={taken} path={path} value={role} set={setRole} /></>}
    </Sheet>
  );
}
