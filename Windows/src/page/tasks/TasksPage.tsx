import { List } from "lucide-react";
import { precise } from "../design/format.ts";
import { IconTile, PageHeader } from "../design/parts.tsx";
import type { Cluster } from "../proxmox/cluster.ts";
import type { Task } from "../proxmox/tasks.ts";
import type { Link } from "../servers/link.ts";
import { Page } from "../shell/Page.tsx";
import type { Subject } from "../shell/place.ts";
import { TaskBrowser } from "./TaskBrowser.tsx";

/** What the whole server has been doing. */
export function TasksPage({ link, tasks, cluster, opened, open }: { link: Link; tasks: Task[]; cluster: Cluster; opened: string | undefined; open: (subject: Subject) => void }) {
  const running = tasks.filter(({ outcome }) => !outcome).length, oldest = tasks.at(-1);
  return (
    <Page isFilled header={<PageHeader tile={<IconTile icon={List} side={42} />} title="Tâches" state={running ? { text: `${running} en cours`, tint: "var(--accent)" } : undefined} facts={[oldest && `Depuis le ${precise(oldest.startedAt)}`]} />}>
      <TaskBrowser link={link} tasks={tasks} opened={opened} cluster={cluster} open={open} />
    </Page>
  );
}
