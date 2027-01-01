import { GripVertical, Layers, type LucideIcon, Pencil, Plus, Server, Trash2, TriangleAlert } from "lucide-react";
import { type ReactNode, useState } from "react";
import { Button } from "../design/buttons.tsx";
import { IconButton, Switch } from "../design/controls.tsx";
import { Anchored, MoreMenu, type Question, QuestionPopover, Sheet } from "../design/overlays.tsx";
import { Block, Empty, IconTile } from "../design/parts.tsx";
import { useReorder } from "../design/reorder.ts";
import { RefusalNotice } from "../machines/marks.tsx";
import optionStyles from "../machines/options/options.module.css";
import type { Firewall, Rule } from "../proxmox/firewall.ts";
import { useStore } from "../store.ts";
import type { FirewallDesk } from "./desk.ts";
import styles from "./firewall.module.css";
import { directions, type Draft, draftOf, factsOf, idleRules, inWords, newDraft, type RuleContext, sentenceOf, verdictOf, verdicts } from "./rules.ts";
import type { Service } from "./services.ts";

type Props = {
  desk: FirewallDesk; firewall: Firewall; context: RuleContext; title?: string;
  /** Said when there is none. */
  nothing: { icon: LucideIcon; text: string };
  /** What is most often let in, a press away. */
  starters: Service[];
  /** Whether adding a rule is what is most worth doing on the page. */
  isMain?: boolean;
  /** A rule that belongs elsewhere than in this list. */
  elsewhere?: { title: string; write: () => void };
  /** Opens the editor on a new rule or on one that is there. */
  write: (draft: Draft) => void;
};

/** The rules in the order they are tried: the first that matches decides. */
export function RuleList({ desk, firewall, context, write }: Pick<Props, "desk" | "firewall" | "context" | "write">) {
  const { rules } = firewall, { groups } = context, idle = idleRules(firewall), { grip, place, held } = useReorder(rules.length, (from, to) => desk.ask([{ is: "moveRule", from, to }]));
  const flawOf = (rule: Rule): Flaw | undefined => {
    const [missing] = context.book.missingIn(rule);
    if (!rule.isOn) return undefined;
    if (idle.has(rule.place)) return { title: "Jamais atteinte", help: "Une règle au-dessus décide déjà pour tout." };
    if (rule.direction === "group" && groups && !groups.some(({ name }) => name === rule.action)) return { title: "Groupe inconnu", help: "Ce groupe n’est plus sur le serveur\u00A0: la règle est sans effet." };
    return missing ? { title: "Adresse inconnue", help: `${missing} n’est dans aucune adresse enregistrée\u00A0: la règle est sans effet.` } : undefined;
  };
  return (
    <div>
      {rules.map(rule => (
        <RuleRow
          key={rule.place} rule={rule} flaw={flawOf(rule)} isHeld={held === rule.place} style={place(rule.place)} isWatched={desk.shutsTheDoor([{ is: "removeRule", place: rule.place }])}
          turn={isOn => desk.ask([{ is: "replaceRule", rule: { ...rule, isOn } }])} edit={() => write(draftOf(rule))} remove={() => desk.ask([{ is: "removeRule", place: rule.place }])}
          handle={rules.length > 1 && <button type="button" className={optionStyles.grip} aria-label="Déplacer" title="Glisser pour changer l’ordre" {...grip(rule.place)}><GripVertical size={16} strokeWidth={1.9} /></button>}
        />
      ))}
    </div>
  );
}

/** With what adds to them. */
export function RulesBlock({ desk, firewall, context, title = "Règles", nothing, starters, isMain = true, elsewhere, write }: Props) {
  const { rules } = firewall, { groups } = context;
  const more = groups && <MoreMenu label="Autres façons d’ajouter" families={[[{ title: "Insérer un groupe de sécurité…", icon: Layers, isOff: !groups.length, help: groups.length ? undefined : "Le serveur n’en a pas encore", choose: () => write(newDraft({ is: "group" })) }, ...(elsewhere ? [{ title: elsewhere.title, icon: Server, choose: elsewhere.write }] : [])]]} />;
  return (
    <Block title={title} count={rules.length || undefined} actions={<div style={{ display: "flex", gap: 8 }}>{more}<Button weight={isMain ? "primary" : "secondary"} icon={Plus} onClick={() => write(newDraft())}>Ajouter une règle</Button></div>}>
      {!rules.length && <Empty icon={nothing.icon} text={nothing.text}>{starters.length > 0 && <div style={{ display: "flex", flexWrap: "wrap", justifyContent: "center", gap: 8 }}>{starters.map(({ name }) => <Button key={name} icon={Plus} onClick={() => write(newDraft({ is: "service", name }))}>{name}</Button>)}</div>}</Empty>}
      {rules.length > 0 && <RuleList desk={desk} firewall={firewall} context={context} write={write} />}
    </Block>
  );
}

/** Why a rule has no effect although it is on. */
type Flaw = { title: string; help: string };

/** One rule, said in a sentence, with what can be done to it. @param isWatched whether taking it away is asked about by something that says more */
function RuleRow({ rule, flaw, isHeld, style, isWatched, turn, edit, remove, handle }: { rule: Rule; flaw: Flaw | undefined; isHeld: boolean; style: React.CSSProperties; isWatched: boolean; turn: (isOn: boolean) => void; edit: () => void; remove: () => void; handle: ReactNode }) {
  const verdict = verdictOf(rule), facts = factsOf(rule), words = inWords(rule);
  return (
    <div data-row data-held={isHeld} data-off={!rule.isOn} className={styles.rule} style={style}>
      <IconTile icon={directions[rule.direction].icon} tint={rule.isOn && !flaw ? (verdict ? verdicts[verdict].tint : "var(--accent)") : undefined} />
      <span title={words}>
        <span>{sentenceOf(rule).map(({ text, isKey }, index) => (isKey ? <b key={index}>{index ? ` ${text}` : text}</b> : ` ${text}`))}</span>
        {facts.length > 0 && <small>{facts.join("   ")}</small>}
      </span>
      {flaw && <span className={styles.flaw} title={flaw.help}><TriangleAlert size={14} aria-hidden />{flaw.title}</span>}
      <div className={styles.small}>
        <IconButton icon={Pencil} label="Modifier" isFilled={false} onClick={edit} />
        {isWatched ? <IconButton icon={Trash2} label="Supprimer" isFilled={false} onClick={remove} /> : <RemoveButton question={"Supprimer cette règle\u00A0?"} perform={remove} />}
        {handle}
      </div>
      <Switch label={words} isOn={rule.isOn} set={turn} />
    </div>
  );
}

/** A bin that asks once. @param consequence what goes with it, when that is not obvious */
export function RemoveButton({ title = "Supprimer", icon = Trash2, question, consequence, perform, disabled }: { title?: string; icon?: LucideIcon; question: string; consequence?: string | undefined; perform: () => void; disabled?: boolean }) {
  const [asked, setAsked] = useState<Question>();
  return (
    <Anchored>
      {(anchor, hook) => (
        <>
          <IconButton icon={icon} label={title} isFilled={false} style={hook} disabled={disabled} onClick={() => setAsked({ text: question, consequence, confirmation: title, perform })} />
          <QuestionPopover anchor={anchor} question={asked} close={() => setAsked(undefined)} />
        </>
      )}
    </Anchored>
  );
}

/** What has just been refused. A rule can be taken up again where it was left. */
export function DeskRefusal({ desk, write }: { desk: FirewallDesk; write: (draft: Draft) => void }) {
  const { refusal } = useStore(desk.value.state), change = refusal?.change;
  // Its place may have become that of another rule.
  const draft = change?.is === "addRule" ? draftOf(change.rule, true) : change?.is === "replaceRule" && desk.firewall.rules[change.rule.place] ? draftOf(change.rule) : undefined;
  return refusal && <RefusalNotice dismiss={() => desk.value.dismissRefusal()} action={draft && <Button onClick={() => { desk.value.dismissRefusal(); write(draft); }}>Corriger</Button>}>{refusal.reason}</RefusalNotice>;
}

/** Why nothing is filtered yet, and what to press for that to change. */
export const Hurdle = ({ icon, text, children }: { icon: LucideIcon; text: string; children?: ReactNode }) => <div className={styles.hurdle}><IconTile icon={icon} tint="var(--warning)" /><p>{text}</p>{children}</div>;

/** Asked before a door is shut. The better answer is often to leave one open. @param title « Plus rien n’entrera dans home-lab » @param confirmation « Tout fermer » @param rescue « Laisser entrer SSH » */
export function ClosingSheet({ desk, title, consequence, confirmation, rescue }: { desk: FirewallDesk; title: string; consequence: string; confirmation: string; rescue: string }) {
  const closing = useStore(desk.closing), close = () => desk.closing.set(undefined);
  if (!closing) return null;
  const { letIn, proceed } = closing, shut = <Button weight={letIn ? "secondary" : "danger"} onClick={() => { close(); proceed(); }}>{confirmation}</Button>;
  return letIn
    ? <Sheet icon={TriangleAlert} title={title} confirmation={rescue} width={500} close={close} confirm={letIn} aside={shut}><p style={{ color: "var(--secondary)" }}>{consequence}</p></Sheet>
    : <Sheet icon={TriangleAlert} title={title} confirmation={confirmation} isDangerous width={460} close={close} confirm={proceed}><p style={{ color: "var(--secondary)" }}>{consequence}</p></Sheet>;
}
