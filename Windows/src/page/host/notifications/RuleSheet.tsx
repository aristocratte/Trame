import { Bell, CircleSlash2, Waypoints } from "lucide-react";
import { useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { Advanced, AnswerRow, CheckedField, Picker, Switch, TextField, Titled, Toggles } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { clockOf, readClock } from "../../proxmox/calendar.ts";
import { addRule, changeRule, type Condition, events, type Hours, type Plan, possibleEvents, readHours, type Rule, severities, type Severity, writeHours } from "../../proxmox/notifications.ts";
import { weekdayNames } from "../backups/words.ts";
import { titleOf } from "./channels.ts";
import type { NotificationsDesk } from "./desk.ts";
import { finished, hoursOf, isRuleReady, patternFlaw, type RuleDraft, severitiesOf, valuesOf, withHours, withSeverities, withValues } from "./drafts.ts";
import styles from "./notifications.module.css";
import { Pairs } from "./Pairs.tsx";
import { capital, jobName, knownKinds, pluralOf, sentenceFor, severityWords } from "./words.ts";

/** What goes where, chosen piece by piece, and said again as a sentence. */
export function RuleSheet({ desk, plan, hosts, draft: first, close }: { desk: NotificationsDesk; plan: Plan; hosts: string[]; draft: RuleDraft; close: () => void }) {
  const [rule, set] = useState(first.rule), { origin } = first, draft = { origin, rule }, known = (name: string) => plan.values.filter(({ field }) => field === name).map(({ value }) => value), expression = rule.conditions.find(({ is }) => is === "expression") as Extract<Condition, { text: string }> | undefined;
  // What can happen here, what a later version tells of, and what the rule already takes.
  const usual = Object.keys(knownKinds), possible = possibleEvents(hosts).map(event => events[event].type as string), chosen = valuesOf(rule, "type") ?? [], kinds = [...usual.filter(kind => possible.includes(kind) || chosen.includes(kind)), ...[...new Set([...known("type"), ...chosen])].filter(kind => !usual.includes(kind)).sort()];
  /** All of them is no condition at all: what comes later is told too. */
  const among = (field: string, all: string[]) => ({ values: valuesOf(rule, field) ?? all, set: (values: string[]) => set(withValues(rule, field, all.every(value => values.includes(value)) ? undefined : values)) });
  const allHosts = [...new Set([...hosts, ...known("hostname")])], jobs = known("job-id"), targets = [...new Set([...plan.targets.map(({ id }) => id), /* Those the rule still leads to, though they are gone. */ ...rule.targets])];
  const confirm = () => void desk.ask(() => (origin ? changeRule(desk.link, origin, rule) : addRule(desk.link, finished(draft, plan))), { is: "rule", draft });
  return (
    <Sheet icon={Bell} title={origin ? "Modifier la règle" : "Nouvelle règle"} confirmation={origin ? "Enregistrer" : "Ajouter"} isReady={isRuleReady(draft)} width={640} close={close} confirm={confirm}>
      <p className={styles.sentence}>{sentenceFor(plan, rule)}</p>
      {expression ? <Titled title="Écrite en JSON dans Proxmox"><pre className={styles.request}>{expression.text}</pre></Titled> : (
        <>
          <Titled title="Dire"><Toggles label="Dire" choices={kinds.map(kind => ({ value: kind, title: capital(pluralOf(kind)) }))} {...among("type", kinds)} /></Titled>
          <Titled title="Gravité"><Toggles label="Gravité" choices={severities.map(severity => ({ value: severity, title: severityWords[severity] }))} values={severitiesOf(rule) ?? severities} set={values => set(withSeverities(rule, values.length === severities.length ? undefined : (values as Severity[])))} /></Titled>
        </>
      )}
      <Titled title="À"><Toggles label="À" choices={targets.map(id => { const target = plan.targets.find(target => target.id === id); return { value: id, title: target ? titleOf(target) : id }; })} values={rule.targets} set={targets => set({ ...rule, targets })} /></Titled>
      <Advanced>
        {!expression && (
          <>
            <HoursField text={hoursOf(rule)} set={text => set(withHours(rule, text))} />
            {(hosts.length > 1 || valuesOf(rule, "hostname")) && <Titled title="Sur"><Toggles label="Sur" choices={allHosts.map(host => ({ value: host, title: host }))} {...among("hostname", allHosts)} /></Titled>}
            {jobs.length > 0 && <Titled title="De ces sauvegardes planifiées"><Toggles label="De ces sauvegardes planifiées" choices={jobs.map(job => ({ value: job, title: jobName(plan, job) }))} values={valuesOf(rule, "job-id") ?? []} set={values => set(withValues(rule, "job-id", values.length ? values : undefined))} /></Titled>}
            <PatternsField rule={rule} set={set} />
            <div>
              <AnswerRow icon={Waypoints} title="Une seule condition suffit"><Switch label="Une seule condition suffit" isOn={rule.isAnyEnough} set={isAnyEnough => set({ ...rule, isAnyEnough })} /></AnswerRow>
              <AnswerRow icon={CircleSlash2} title="Tout sauf cela"><Switch label="Tout sauf cela" isOn={rule.isInverted} set={isInverted => set({ ...rule, isInverted })} /></AnswerRow>
            </div>
          </>
        )}
        <Titled title="Note"><TextField label="Note" value={rule.comment} set={comment => set({ ...rule, comment })} /></Titled>
      </Advanced>
    </Sheet>
  );
}

/** At any time, or some days from one hour to another. */
function HoursField({ text, set }: { text: string | undefined; set: (text: string | undefined) => void }) {
  const hours = text === undefined ? undefined : readHours(text), change = (news: Partial<Hours>) => { const next = { ...hours!, ...news }; if (next.start <= next.end) set(writeHours(next)); return next.start <= next.end; };
  return (
    <Titled title="Quand">
      <div className={styles.hours}>
        <Segments label="Quand" choices={[{ value: "always", title: "À toute heure" }, { value: "some", title: "À certaines heures" }]} value={text === undefined ? "always" : "some"} choose={value => set(value === "some" ? "08:00-20:00" : undefined)} />
        {hours && <><HourEntry title="De" time={hours.start} set={start => change({ start })} /><HourEntry title="À" time={hours.end} set={end => change({ end })} /></>}
      </div>
      {hours && <Toggles label="Jours" choices={weekdayNames.map((name, index) => ({ value: String(index + 1), title: name.slice(0, 3) }))} values={hours.days.map(String)} set={days => days.length && change({ days: days.map(Number).sort((a, b) => a - b) })} />}
      {text !== undefined && !hours && <TextField label="Heures" value={text} set={set} placeholder="mon..fri 8:00-18:00" />}
    </Titled>
  );
}
/** `08:00`, typed. Red as long as it makes no sense there. @param set says whether it does */
function HourEntry({ title, time, set }: { title: string; time: number; set: (time: number) => boolean }) {
  const [typing, type] = useState<{ text: string; isRefused: boolean }>();
  return <span>{title.toLowerCase()}<TextField label={title} value={typing?.text ?? clockOf(time)} set={text => { const read = readClock(text); type({ text, isRefused: read === undefined || !set(read) }); }} isRefused={typing?.isRefused} onBlur={() => type(undefined)} style={{ width: 66 }} /></span>;
}

/** Conditions for whoever knows how to write them. */
function PatternsField({ rule, set }: { rule: Rule; set: (rule: Rule) => void }) {
  const { conditions } = rule, places = conditions.flatMap((condition, place) => (condition.is === "pattern" ? [{ place, condition }] : [])), change = (conditions: Condition[]) => set({ ...rule, conditions });
  return (
    <Pairs title="Expressions régulières" addition="Ajouter une expression" items={places} add={() => change([...conditions, { is: "pattern", field: "job-id", pattern: "" }])} remove={index => change(conditions.toSpliced(places[index]!.place, 1))} row={({ place, condition }) => (
      <>
        <Picker label="Champ" value={condition.field} set={field => change(conditions.with(place, { ...condition, field }))} choices={[{ value: "type", title: "Genre" }, { value: "hostname", title: "Serveur" }, { value: "job-id", title: "Sauvegarde planifiée" }, ...(["type", "hostname", "job-id"].includes(condition.field) ? [] : [{ value: condition.field, title: condition.field }])]} width="100%" />
        <CheckedField label="Expression" value={condition.pattern} set={pattern => change(conditions.with(place, { ...condition, pattern }))} placeholder="^backup-" flaw={patternFlaw(condition.pattern)} />
      </>
    )} />
  );
}
