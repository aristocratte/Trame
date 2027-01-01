import { Check, ChevronRight, List, ListFilter } from "lucide-react";
import { type KeyboardEvent, useEffect, useRef, useState } from "react";
import { Button } from "../design/buttons.tsx";
import { brief, fullMonth, precise } from "../design/format.ts";
import { MoreMenu } from "../design/overlays.tsx";
import { Block, Empty, IconTile } from "../design/parts.tsx";
import type { Cluster } from "../proxmox/cluster.ts";
import { machineOf, type Task } from "../proxmox/tasks.ts";
import type { Link } from "../servers/link.ts";
import type { Subject } from "../shell/place.ts";
import { machineIcon } from "../words/machines.ts";
import { counted } from "../words/french.ts";
import { failureOfTask, familyTitles, type TaskFamily, taskIcon, taskWords } from "../words/tasks.ts";
import { lasted, type Stretch, stretchesOf } from "./task.ts";
import { TaskLog } from "./TaskLog.tsx";
import styles from "./tasks.module.css";

type Props = {
  link: Link;
  /** Newest first. */
  tasks: Task[];
  /** The one somebody came for. Otherwise the latest one shows. */
  opened: string | undefined;
  /** To name the machines. Not on the page of one, where it is always the same. */
  cluster?: Cluster;
  open?: (subject: Subject) => void;
};

/** What somebody looks at, from the moment they come for a task until they come for another. */
type Visit = { chosen: string | undefined; family: TaskFamily | undefined; onlyFailures: boolean };
const visitTo = (task: string | undefined): Visit => ({ chosen: task, family: undefined, onlyFailures: false });

/** Tasks on the left, the log of the chosen one on the right. */
export function TaskBrowser({ link, tasks, opened, cluster, open }: Props) {
  const [visit, setVisit] = useState(visitTo(opened)), { family, onlyFailures } = visit;
  // What is on show stays when nobody asks for anything any more.
  useEffect(() => {
    if (opened) setVisit(visitTo(opened));
  }, [opened]);
  if (!tasks.length) return <Empty icon={List} text="Aucune tâche" />;

  const isOfFamily = (task: Task) => !family || taskWords(task.kind).family === family, failures = tasks.filter(task => isOfFamily(task) && failureOfTask(task)).length;
  const shown = tasks.filter(task => isOfFamily(task) && (!onlyFailures || failureOfTask(task))), current = shown.find(({ id }) => id === visit.chosen) ?? shown[0];
  const families = (Object.keys(familyTitles) as TaskFamily[]).filter(family => tasks.some(({ kind }) => taskWords(kind).family === family));
  const choice = (title: string, value: TaskFamily | undefined) => ({ title, ...(family === value ? { icon: Check } : {}), choose: () => setVisit({ ...visit, family: value }) });
  const machine = current && cluster?.machines.find(({ id }) => id === machineOf(current));
  return (
    <div className={styles.browser}>
      <div>
        <Block
          title={family ? familyTitles[family] : "Historique"} count={shown.length}
          actions={
            <div className={styles.actions}>
              {(failures > 0 || onlyFailures) && (
                <button type="button" className={styles.failures} aria-pressed={onlyFailures} title={onlyFailures ? "Tout montrer" : "Ne montrer que les échecs"} onClick={() => setVisit({ ...visit, onlyFailures: !onlyFailures })}>
                  {counted(failures, "échec")}
                </button>
              )}
              {families.length > 1 && <MoreMenu icon={ListFilter} label="Choisir un type de tâche" families={[[choice("Tout", undefined)], families.map(family => choice(familyTitles[family], family))]} />}
            </div>
          }
        >
          {shown.length ? <Lines tasks={shown} selection={current?.id} cluster={cluster} select={chosen => setVisit({ ...visit, chosen })} /> : <Empty icon={Check} text={onlyFailures ? "Aucun échec" : "Rien de ce type"} />}
        </Block>
      </div>
      <div>{current && <TaskLog key={current.id} link={link} task={current} action={machine && open && <Button weight="quiet" icon={machineIcon(machine)} onClick={() => open({ is: "machine", id: machine.id, tab: "summary" })}>{machine.name}</Button>} />}</div>
    </div>
  );
}

/** A part of a history: all of it when it is short, a month when it is not. */
function groupsOf(tasks: Task[]): { title: string | undefined; stretches: Stretch[] }[] {
  const whole = stretchesOf(tasks);
  // About what a window shows at once.
  if (whole.length <= 20) return [{ title: undefined, stretches: whole }];
  return [...Map.groupBy(tasks, ({ startedAt }) => fullMonth(startedAt))].map(([title, tasks]) => ({ title, stretches: stretchesOf(tasks) }));
}

function Lines({ tasks, selection, cluster, select }: { tasks: Task[]; selection: string | undefined; cluster: Cluster | undefined; select: (task: string) => void }) {
  const box = useRef<HTMLDivElement>(null), groups = groupsOf(tasks);
  // Somebody may have come for one that is folded with others.
  const [unfolded, setUnfolded] = useState<string[]>(() => groups.flatMap(({ stretches }) => stretches).filter(([, ...earlier]) => earlier.some(({ id }) => id === selection)).map(stretch => stretch.at(-1)!.id));
  useEffect(() => void box.current?.querySelector('[aria-current="true"]')?.scrollIntoView({ block: "nearest" }), [selection]);
  const move = (event: KeyboardEvent<HTMLDivElement>) => {
    const step = { ArrowDown: 1, ArrowUp: -1 }[event.key];
    if (!step) return;
    event.preventDefault();
    const lines = [...event.currentTarget.querySelectorAll<HTMLElement>("[data-task]")], next = lines[lines.findIndex(line => line.ariaCurrent === "true") + step];
    if (!next) return;
    next.focus();
    select(next.dataset.task!);
  };
  return (
    <div ref={box} className={styles.list} onKeyDown={move}>
      {groups.map(({ title, stretches }) => (
        <section key={title ?? ""}>
          {title && <h3>{title}</h3>}
          {stretches.map(stretch => {
            const [latest, ...earlier] = stretch, oldest = stretch.at(-1)!.id, isOpen = unfolded.includes(oldest);
            return (
              <div key={oldest}>
                <Row stretch={stretch} cluster={cluster} isCurrent={latest.id === selection || (!isOpen && earlier.some(({ id }) => id === selection))} isOpen={isOpen} choose={() => { select(latest.id); if (earlier.length) setUnfolded(isOpen ? unfolded.filter(id => id !== oldest) : [...unfolded, oldest]); }} />
                {isOpen && earlier.map(task => (
                  <button key={task.id} type="button" data-task={task.id} className={styles.moment} aria-current={task.id === selection} onClick={() => select(task.id)}>
                    <span>{precise(task.startedAt)}</span>
                    <span>{lasted(task)}</span>
                  </button>
                ))}
              </div>
            );
          })}
        </section>
      ))}
    </div>
  );
}

/** A success is quiet, a failure says why. */
function Row({ stretch, cluster, isCurrent, isOpen, choose }: { stretch: Stretch; cluster: Cluster | undefined; isCurrent: boolean; isOpen: boolean; choose: () => void }) {
  const [task, ...earlier] = stretch, failure = failureOfTask(task), id = machineOf(task), machine = cluster?.machines.find(machine => machine.id === id);
  return (
    <button type="button" data-task={task.id} className={styles.row} aria-current={isCurrent} {...(earlier.length ? { "aria-expanded": isOpen } : {})} onClick={choose}>
      {/* On the surface of a choice, a tile without colour would not show. */}
      <IconTile icon={taskIcon(task.kind)} tint={failure ? "var(--danger)" : !task.outcome ? "var(--accent)" : isCurrent ? "var(--ink)" : undefined} />
      <span>
        <span>
          <b>{taskWords(task.kind).title}</b>
          <span>{brief(task.startedAt)}</span>
        </span>
        <span>
          {cluster && (machine ? <span style={{ color: "var(--ink)" }}>{machine.name}</span> : id !== undefined ? <span>{`machine ${id}, supprimée`}</span> : task.subject && <span>{task.subject}</span>)}
          {earlier.length > 0 && <span>{`${stretch.length} fois`}</span>}
          <span>{task.user}</span>
          {!task.outcome ? <span style={{ color: "var(--accent)" }}>En cours</span> : !earlier.length && <span>{lasted(task)}</span>}
          {earlier.length > 0 && <ChevronRight size={12} strokeWidth={2.4} aria-hidden />}
        </span>
        {failure && <small>{failure}</small>}
      </span>
    </button>
  );
}
