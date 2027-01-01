import { BellOff, CalendarX2, ChartNoAxesCombined, Plus, SlidersHorizontal, Trash2, Undo2 } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { IconButton, Switch } from "../../design/controls.tsx";
import { brief } from "../../design/format.ts";
import { Anchored, MoreMenu, type Question, QuestionPopover } from "../../design/overlays.tsx";
import { Block, Empty, Explanation, ListRow, StateText } from "../../design/parts.tsx";
import { failureOf, valueOf } from "../../machines/file.ts";
import { RefusalNotice } from "../../machines/marks.tsx";
import { changeJob } from "../../proxmox/backupJobs.ts";
import { changeMetrics, type MetricServer, removeMetrics } from "../../proxmox/metrics.ts";
import { audienceOf, changeRule, changeTarget, events, type Origin, possibleEvents, reaches, removeRule, type Rule, type Target } from "../../proxmox/notifications.ts";
import { useStore } from "../../store.ts";
import { whenWords } from "../backups/words.ts";
import { useHost } from "../host.ts";
import { HostFrame } from "../HostFrame.tsx";
import { channelOf, channels, channelsOf, placeOf, silenceOf, titleOf } from "./channels.ts";
import { type Content, NotificationsDesk } from "./desk.ts";
import { draftOfTarget, metricDraft, newTarget, ruleTelling, valuesOf } from "./drafts.ts";
import { MetricSheet, metricTitle } from "./MetricSheet.tsx";
import { RuleSheet } from "./RuleSheet.tsx";
import { TargetSheet } from "./TargetSheet.tsx";
import { capital, eventWords, iconFor, saidTogether, sentenceFor } from "./words.ts";

/** What the server tells, and to whom. */
export function NotificationsPage() {
  const { session: { link }, cluster } = useHost(), desk = useMemo(() => new NotificationsDesk(link), [link]), { content: reading, metrics, refusal, sheet } = useStore(desk.state), content = valueOf(reading), servers = valueOf(metrics), failure = failureOf(reading), hosts = cluster.nodes.map(({ id }) => id), close = () => desk.open(undefined);
  useEffect(() => {
    const load = () => void desk.load();
    load();
    window.addEventListener("focus", load);
    return () => window.removeEventListener("focus", load);
  }, [desk]);
  const first = content && channelsOf(content.plan)[0], again = refusal?.sheet;
  return (
    <HostFrame section="notifications" isAboutOne={false} commands={first && <Button weight="primary" icon={Plus} onClick={() => desk.open({ is: "target", draft: newTarget(first) })}>Nouvelle destination</Button>}>
      {refusal && <RefusalNotice dismiss={desk.dismiss} action={again && <Button onClick={() => { desk.dismiss(); desk.open(again); }}>Corriger</Button>}>{refusal.reason}</RefusalNotice>}
      {failure && <Explanation>{failure}</Explanation>}
      {content && (
        <>
          <Block title="Destinations" count={content.plan.targets.length}><div>{content.plan.targets.map(target => <TargetRow key={target.id} desk={desk} content={content} target={target} />)}</div></Block>
          <RulesBlock desk={desk} content={content} hosts={hosts} />
        </>
      )}
      {/* A server that does not answer says so once. */}
      {(content || servers) && (servers ? <MetricsBlock desk={desk} servers={servers} /> : failureOf(metrics) && <Block title="Mesures"><Explanation>{failureOf(metrics)!}</Explanation></Block>)}
      {content && sheet?.is === "target" && <TargetSheet desk={desk} content={content} draft={sheet.draft} close={close} />}
      {content && sheet?.is === "rule" && <RuleSheet desk={desk} plan={content.plan} hosts={hosts} draft={sheet.draft} close={close} />}
      {sheet?.is === "metrics" && <MetricSheet desk={desk} taken={servers?.map(({ id }) => id) ?? []} draft={sheet.draft} close={close} />}
    </HostFrame>
  );
}

const beside = { margin: "0 6px" };
/** What is rarely done to something: delete it, or put it back when it is Proxmox's own. */
function OriginMenu({ origin, question, consequence, remove }: { origin: Origin; question: string; consequence?: string | undefined; remove: () => void }) {
  const [asked, ask] = useState<Question>();
  return (
    <Anchored>
      {(anchor, hook) => (
        <span style={hook}>
          <MoreMenu label="Autres actions" families={[[origin === "user-created" ? { title: "Supprimer…", icon: Trash2, isDangerous: true, choose: () => ask({ text: question, consequence, confirmation: "Supprimer", perform: remove }) } : { title: "Remettre comme à l’origine", icon: Undo2, isOff: origin === "builtin", help: origin === "builtin" ? "Rien n’y a été changé" : undefined, choose: remove }]]} />
          <QuestionPopover anchor={anchor} question={asked} close={() => ask(undefined)} />
        </span>
      )}
    </Anchored>
  );
}

/** Where the server can send what it has to say, and whether it gets there. */
function TargetRow({ desk, content: { plan, accounts }, target }: { desk: NotificationsDesk; content: Content; target: Target }) {
  const { link } = desk, channel = channelOf(target.route), { title: usual, icon } = channels[channel], title = titleOf(target), trial = desk.state.get().trials[target.id], isReached = reaches(plan, target.id), flaw = isReached ? silenceOf(target, accounts) : "Aucune règle n’y mène";
  const lost = plan.rules.filter(({ origin, targets }) => origin === "user-created" && targets.join() === target.id).map(rule => `« ${sentenceFor(plan, rule)} »`);
  return (
    <ListRow icon={icon} {...(target.isOn ? { tint: flaw ? "var(--warning)" : "var(--good)" } : {})} title={title} detail={[usual !== title && usual, placeOf(target, accounts), flaw].filter(Boolean).join("\u2003")}>
      {trial?.is === "running" && <span style={{ color: "var(--secondary)" }}>Essai…</span>}
      {/* The mail of the server takes everything, and only finds out later whether it can be delivered. */}
      {trial?.is === "left" && <StateText text={`${channel === "mail" ? "Confié au serveur" : "Parti"} à ${brief(trial.at)}`} tint="var(--good)" />}
      {trial?.is === "failed" && <StateText text="Pas parti" tint="var(--danger)" />}
      {!isReached && <Button onClick={() => desk.open({ is: "rule", draft: ruleTelling(["failedBackup"], plan, target.id) })}>Y envoyer…</Button>}
      <Button disabled={trial?.is === "running"} onClick={() => void desk.test(target)}>Essayer</Button>
      <IconButton icon={SlidersHorizontal} label="Modifier" onClick={() => desk.open({ is: "target", draft: draftOfTarget(target) })} />
      <span style={beside}><Switch label="Active" isOn={target.isOn} set={isOn => void desk.ask(() => changeTarget(link, target, { ...target, isOn }))} /></span>
      <OriginMenu origin={target.origin} question={`Supprimer ${title}\u00A0?`} consequence={lost.length ? `Cette règle disparaît avec elle\u00A0: ${lost.join(", ")}.` : undefined} remove={() => void desk.remove(target, plan)} />
    </ListRow>
  );
}

const originWords = ({ id, comment, origin }: Rule) => (origin === "user-created" ? comment || id : origin === "builtin" ? "Règle de Proxmox" : "Règle de Proxmox, modifiée");
/** What goes where, in sentences, and what nobody would hear of. */
function RulesBlock({ desk, content: { plan, strays }, hosts }: { desk: NotificationsDesk; content: Content; hosts: string[] }) {
  const { link } = desk, hasNone = !plan.targets.length, open = new Set(plan.targets.filter(({ isOn }) => isOn).map(({ id }) => id));
  const silence = (title: string, audience: "nobody" | "sometimes") => {
    const unheard = possibleEvents(hosts).filter(event => audienceOf(plan, event, hosts) === audience);
    // Something that fails unheard is worse than something that goes well.
    return unheard.length > 0 && <ListRow icon={BellOff} {...(unheard.some(event => events[event].severity === "error") ? { tint: "var(--warning)" } : {})} title={title} detail={capital(saidTogether(unheard.map(event => eventWords[event])))}><Button disabled={hasNone} onClick={() => desk.open({ is: "rule", draft: ruleTelling(unheard, plan) })}>Prévenir…</Button></ListRow>;
  };
  return (
    <Block title="Qui reçoit quoi" actions={<Button icon={Plus} disabled={hasNone} onClick={() => desk.open({ is: "rule", draft: ruleTelling(["failedBackup"], plan) })}>Nouvelle règle</Button>}>
      <div>
        {plan.rules.map(rule => (
          <ListRow key={rule.id} icon={iconFor(valuesOf(rule, "type") ?? [])} {...(rule.isOn ? { tint: rule.targets.some(target => open.has(target)) ? "var(--good)" : "var(--warning)" } : {})} title={sentenceFor(plan, rule)} detail={originWords(rule)}>
            <IconButton icon={SlidersHorizontal} label="Modifier" onClick={() => desk.open({ is: "rule", draft: { origin: rule, rule } })} />
            <span style={beside}><Switch label="Active" isOn={rule.isOn} set={isOn => void desk.ask(() => changeRule(link, rule, { ...rule, isOn }))} /></span>
            <OriginMenu origin={rule.origin} question={"Supprimer cette règle\u00A0?"} remove={() => void desk.ask(() => removeRule(link, rule.id))} />
          </ListRow>
        ))}
        {silence("Personne n’est prévenu", "nobody")}
        {silence("Personne n’est prévenu dans certains cas", "sometimes")}
        {/* A scheduled backup made to write its own mails, or to say nothing. */}
        {strays.map(job => (
          <ListRow key={job.id} icon={CalendarX2} tint="var(--warning)" title={`La sauvegarde « ${whenWords(job.schedule)} » ne suit pas ces règles`} detail={job.notice === "none" ? "Elle ne prévient personne" : `Elle écrit elle-même à ${job.recipients || "root"}`}>
            <Button onClick={() => void desk.ask(() => changeJob(link, job, { ...job, notice: "notification-system", recipients: "" }))}>Suivre ces règles</Button>
          </ListRow>
        ))}
      </div>
    </Block>
  );
}

/** The databases the figures of the server are sent to. */
function MetricsBlock({ desk, servers }: { desk: NotificationsDesk; servers: MetricServer[] }) {
  const { link } = desk, add = (title: string) => <Button icon={Plus} onClick={() => desk.open({ is: "metrics", draft: metricDraft() })}>{title}</Button>;
  return (
    <Block title="Mesures" count={servers.length || undefined} actions={servers.length > 0 && add("Ajouter")}>
      {!servers.length && <Empty icon={ChartNoAxesCombined} text="Les mesures du serveur restent chez lui">{add("Envoyer à InfluxDB ou Graphite")}</Empty>}
      {servers.length > 0 && (
        <div>
          {servers.map(server => (
            <ListRow key={server.id} icon={ChartNoAxesCombined} {...(server.isOn ? { tint: "var(--good)" } : {})} title={server.id} detail={`${metricTitle(server.kind)}\u2003${server.server}:${server.port}`}>
              {server.kind.is !== "other" && <IconButton icon={SlidersHorizontal} label="Modifier" onClick={() => desk.open({ is: "metrics", draft: metricDraft(server) })} />}
              <span style={beside}><Switch label="Active" isOn={server.isOn} set={isOn => void desk.ask(() => changeMetrics(link, server, { ...server, isOn }))} /></span>
              <OriginMenu origin="user-created" question={`Ne plus envoyer à ${server.id}\u00A0?`} consequence="Ce qu’il a déjà reçu y reste." remove={() => void desk.ask(() => removeMetrics(link, server.id))} />
            </ListRow>
          ))}
        </div>
      )}
    </Block>
  );
}
