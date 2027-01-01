import { useEffect, useState } from "react";
import { Explanation } from "../design/parts.tsx";
import { type Cluster, loadOf, type Machine } from "../proxmox/cluster.ts";
import type { Session } from "../servers/session.ts";
import { Page } from "../shell/Page.tsx";
import type { Subject } from "../shell/place.ts";
import { TaskBrowser } from "../tasks/TaskBrowser.tsx";
import { updated } from "../tasks/task.ts";
import { AccessPage } from "./access/AccessPage.tsx";
import { BackupsPage } from "./backups/BackupsPage.tsx";
import { ChangesBar } from "./ChangesBar.tsx";
import { ConsolePage } from "./console/ConsolePage.tsx";
import { MachineContext, useMachine, useMachineOf } from "./context.ts";
import { failureOf, valueOf } from "./file.ts";
import { FirewallPage } from "./firewall/FirewallPage.tsx";
import { HardwarePage } from "./hardware/HardwarePage.tsx";
import { titleOf } from "./jobs.ts";
import { MachineHeader } from "./MachineHeader.tsx";
import { RefusalNotice, Spotlight } from "./marks.tsx";
import { OptionsPage } from "./options/OptionsPage.tsx";
import { SnapshotsPage } from "./snapshots/SnapshotsPage.tsx";
import { MachineSummary } from "./summary/MachineSummary.tsx";
import type { MachineTab } from "./tabs.ts";

type Props = { session: Session; cluster: Cluster; machine: Machine; subject: Extract<Subject, { is: "machine" }>; open: (subject: Subject) => void };

/** Everything about one machine, and everything that can be done to it. */
export function MachinePage({ session, cluster, machine, subject, open }: Props) {
  const target = useMachineOf(session, cluster, machine, open), { file, known } = target, { tab } = subject, job = known.jobs[machine.id];
  useEffect(() => void file.load(session.link, machine, session.storagesFor(machine.node, "backup")), [file, known.endedJobs[machine.id], !!loadOf(machine)]);
  return (
    <MachineContext value={target}>
      <Spotlight value={useSpotlight(subject)}>
        <Page part={`${machine.id} ${tab}`} isFilled={tab === "tasks" || tab === "console"} header={<MachineHeader key={machine.id} />}>
          {job?.failure && <RefusalNotice dismiss={() => session.dismissFailure(machine.id)}>{`${titleOf(job.job)}\u00A0: ${job.failure}`}</RefusalNotice>}
          <Part tab={tab} task={subject.task} />
        </Page>
        <ChangesBar />
      </Spotlight>
    </MachineContext>
  );
}

/** The setting somebody has just asked for, until the eye has found it. */
function useSpotlight(subject: Extract<Subject, { is: "machine" }>): string | undefined {
  const [found, setFound] = useState(subject.setting);
  useEffect(() => {
    setFound(subject.setting);
    const timer = setTimeout(() => setFound(undefined), 1_800);
    return () => clearTimeout(timer);
  }, [subject]);
  return found;
}

function Part({ tab, task }: { tab: MachineTab; task: string | undefined }) {
  switch (tab) {
    case "summary": return <MachineSummary />;
    case "console": return <ConsolePage />;
    case "hardware": return <HardwarePage />;
    case "options": return <OptionsPage />;
    case "snapshots": return <SnapshotsPage />;
    case "backups": return <BackupsPage />;
    case "firewall": return <FirewallPage />;
    case "access": return <AccessPage />;
    case "tasks": return <MachineTasks opened={task} />;
  }
}

/** Everything done to one machine that the server still remembers: what was read when the page opened, and what has started since. */
function MachineTasks({ opened }: { opened: string | undefined }) {
  const { session, known, machine, state } = useMachine(), tasks = valueOf(state.tasks), failure = failureOf(state.tasks);
  if (failure) return <Explanation>{failure}</Explanation>;
  return tasks ? <TaskBrowser link={session.link} tasks={updated(tasks, known.tasks.filter(({ subject }) => subject === String(machine.id)))} opened={opened} /> : null;
}
