import { amount, percent } from "../design/format.ts";
import { type Cluster, free, isTight, loadOf, type Machine, share } from "../proxmox/cluster.ts";
import { machineOf, type Task } from "../proxmox/tasks.ts";
import type { Subject } from "../shell/place.ts";
import { taskWords } from "../words/tasks.ts";

/** Something about the server that deserves a look, and where it is settled. */
export type Attention = {
  id: string;
  about: "backup" | "storage" | "memory" | "task";
  title: string;
  detail: string;
  /** What the button says, and where it leads. */
  remedy: string;
  place: Subject;
};

/**
 * The gravest first. Nothing when all is well.
 * @param unplanned machines that no scheduled backup takes, once that is known.
 */
export function attentions(cluster: Cluster, tasks: Task[], unplanned: ReadonlySet<number> | undefined, now: number): Attention[] {
  return [...storages(cluster), ...failures(tasks, cluster, now), ...memory(cluster), ...backups(cluster, unplanned)];
}

const storages = ({ storages }: Cluster): Attention[] =>
  storages.flatMap(({ id, name, usage }) =>
    usage && isTight(usage)
      ? [{ id: `storage ${id}`, about: "storage", title: `${name} est plein à ${percent(share(usage))}`, detail: `${amount(free(usage))} libres`, remedy: "Faire de la place", place: { is: "storage", id } }]
      : []);

/** Those of the last day, unless the same thing has gone well since. */
function failures(tasks: Task[], { machines }: Cluster, now: number): Attention[] {
  const seen = new Set<string>();
  const latest = [...tasks].sort((a, b) => b.startedAt - a.startedAt).filter(({ kind, subject }) => !seen.has(`${kind} ${subject}`) && seen.add(`${kind} ${subject}`));
  return latest.flatMap((task): Attention[] => {
    const { title, family } = taskWords(task.kind), { outcome } = task;
    // A console that is closed often ends as a failure, and nobody cares.
    if (!outcome || outcome.is === "succeeded" || family === "consoles" || now - task.startedAt >= 86_400) return [];
    const machine = machines.find(({ id }) => id === machineOf(task));
    return [{
      id: `task ${task.id}`, about: "task", title: `${[title, machine?.name].filter(Boolean).join("\u00A0: ")} a échoué`,
      detail: outcome.is === "failed" ? outcome.reason : "Interrompue avant la fin", remedy: "Voir", place: { is: "tasks" },
    }];
  });
}

/** A little more than there is does no harm: few machines ever take all they may. */
const memory = ({ nodes, machines }: Cluster): Attention[] =>
  nodes.flatMap(({ id, load }): Attention[] => {
    const running = machines.filter(machine => machine.node === id && loadOf(machine));
    const promised = running.reduce((sum, machine) => sum + machine.limits.memory, 0);
    const largest = running.reduce<Machine | undefined>((most, machine) => (!most || machine.limits.memory > most.limits.memory ? machine : most), undefined);
    if (!load || !largest || promised <= load.memory.total * 1.1) return [];
    return [{
      id: `memory ${id}`, about: "memory", title: `Les machines ont droit à ${amount(promised)} de mémoire, ${id} en a ${amount(load.memory.total)}`,
      detail: "Si elles prennent tout, Linux en arrêtera une", remedy: `Régler ${largest.name}`, place: { is: "machine", id: largest.id, tab: "hardware" },
    }];
  });

function backups({ machines }: Cluster, unplanned: ReadonlySet<number> | undefined): Attention[] {
  const left = machines.filter(machine => unplanned?.has(machine.id) && machine.state.is !== "template"), [first] = left;
  if (!first) return [];
  const isAlone = left.length === 1;
  return [{
    id: "backup", about: "backup", title: isAlone ? `${first.name} n’a pas de sauvegarde planifiée` : `${left.length} machines n’ont pas de sauvegarde planifiée`,
    detail: isAlone ? `${first.kind === "container" ? "CT" : "VM"} ${first.id}` : left.map(({ name }) => name).join(", "), remedy: "Planifier", place: { is: "host", section: "backups" },
  }];
}
