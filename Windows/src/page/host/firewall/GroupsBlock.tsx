import { Layers, Pencil, Plus } from "lucide-react";
import { useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { CheckedField, IconButton, TextField, Titled } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { Block, ListRow } from "../../design/parts.tsx";
import { checkedName, flawIn } from "../../firewall/address.ts";
import type { FirewallDesk } from "../../firewall/desk.ts";
import { DeskRefusal, RemoveButton, RuleList } from "../../firewall/RulesBlock.tsx";
import { type Draft, groupSummary, newDraft, type RuleContext } from "../../firewall/rules.ts";
import { addGroup, type Group, removeGroup, renameGroup } from "../../proxmox/firewall.ts";
import { useStore } from "../../store.ts";
import { useHost } from "../host.ts";
import type { ServerFirewallDesk } from "./desk.ts";
import { DoorWatch } from "./DoorWatch.tsx";
import styles from "./server.module.css";
import { placeOf, type SharedUses } from "./uses.ts";

/** Rules written once for the hosts and the machines that insert them. A group opens in place, on its rules. @param write opens the editor on a rule of a group */
export function GroupsBlock({ desk, uses, context, write }: { desk: ServerFirewallDesk; uses: SharedUses; context: RuleContext; write: (draft: Draft, desk: FirewallDesk) => void }) {
  const { session: { link } } = useHost(), { groups } = desk, [opened, open] = useState<string>(), /** Without a group, a new one. */ [writing, setWriting] = useState<{ group?: Group }>();
  return (
    <Block title="Groupes de sécurité" count={groups.length || undefined} actions={<Button icon={Plus} title="Des règles écrites une fois, à insérer dans plusieurs machines" onClick={() => setWriting({})}>Créer un groupe</Button>}>
      {groups.length > 0 && (
        <div>
          {groups.map(group => {
            const { name, comment } = group, users = uses.ofGroup(name);
            return (
              <div key={name}>
                <ListRow icon={Layers} title={name} detail={[groupSummary(group), placeOf(users), comment].filter(Boolean).join("\u2003")}>
                  <Button onClick={() => open(opened === name ? undefined : name)}>{opened === name ? "Fermer" : "Règles"}</Button>
                  <IconButton icon={Pencil} label="Renommer" isFilled={false} onClick={() => setWriting({ group })} />
                  <RemoveButton question={`Supprimer ${name} et ses règles\u00A0?`} consequence={desk.isDoor(name) ? "Cet ordinateur ne pourra plus revenir\u00A0: il n’entre que par ses règles." : uses.warning(users)} perform={() => void desk.ask(() => removeGroup(link, name))} />
                </ListRow>
                {opened === name && <GroupRules desk={desk} rules={desk.group(name)} context={context} write={write} />}
              </div>
            );
          })}
        </div>
      )}
      {writing && <GroupSheet group={writing.group} others={groups.map(({ name }) => name).filter(name => name !== writing.group?.name)} close={() => setWriting(undefined)} confirm={(name, comment) => { open(undefined); void desk.ask(() => (writing.group ? renameGroup(link, writing.group.name, name, comment) : addGroup(link, name, comment))); }} />}
    </Block>
  );
}

function GroupRules({ desk, rules, context, write }: { desk: ServerFirewallDesk; rules: FirewallDesk; context: RuleContext; write: (draft: Draft, desk: FirewallDesk) => void }) {
  const firewall = rules.in(useStore(rules.value.state)), writeOne = (draft: Draft) => write(draft, rules);
  return (
    <div className={styles.group}>
      <DeskRefusal desk={rules} write={writeOne} />
      <RuleList desk={rules} firewall={firewall} context={context} write={writeOne} />
      <Button icon={Plus} onClick={() => writeOne(newDraft())}>Ajouter une règle</Button>
      <DoorWatch desk={desk} watched={rules} />
    </div>
  );
}

/** The name of a group, and what it is for. */
function GroupSheet({ group, others, close, confirm }: { group: Group | undefined; others: string[]; close: () => void; confirm: (name: string, comment: string) => void }) {
  const [name, setName] = useState(group?.name ?? ""), [comment, setComment] = useState(group?.comment ?? ""), flaw = flawIn(() => checkedName(name, others, 18));
  return (
    <Sheet icon={Layers} title={group?.name ?? "Nouveau groupe"} confirmation={group ? "Enregistrer" : "Créer"} isReady={!flaw && (name !== group?.name || comment !== group.comment)} width={460} close={close} confirm={() => confirm(name.trim(), comment)}>
      <Titled title="Nom"><CheckedField label="Nom" value={name} set={setName} placeholder="web" flaw={name.length < 2 ? undefined : flaw} /></Titled>
      <Titled title="Commentaire"><TextField label="Commentaire" value={comment} set={setComment} /></Titled>
    </Sheet>
  );
}
