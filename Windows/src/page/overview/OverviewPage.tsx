import { CalendarX2, HardDrive, ListTodo, type LucideIcon, MemoryStick, Plus, Server as Rack } from "lucide-react";
import { Button } from "../design/buttons.tsx";
import { coarse } from "../design/format.ts";
import { Block, IconTile, ListRow, PageHeader, Rows } from "../design/parts.tsx";
import { type Cluster, isStarting } from "../proxmox/cluster.ts";
import type { Known, Session } from "../servers/session.ts";
import type { Subject } from "../shell/place.ts";
import { Page } from "../shell/Page.tsx";
import { type Attention, attentions } from "./attention.ts";
import { HostUsage } from "./HostUsage.tsx";
import { MachineTable } from "./MachineTable.tsx";

/** A server as a whole: what deserves a look, what it has left, and its machines. */
export function OverviewPage({ session, known, cluster, open }: { session: Session; known: Known; cluster: Cluster; open: (subject: Subject) => void }) {
  const [node] = cluster.nodes, details = node && known.hosts[node.id], state = stateOf(known, cluster), uptime = node?.load?.uptime;
  const points = attentions(cluster, known.tasks, known.unplanned, Date.now() / 1000);
  return (
    <Page
      header={
        <PageHeader
          tile={<IconTile icon={Rack} tint={state.tint} side={42} />}
          title={session.server.name} state={state}
          facts={[details && `Proxmox VE ${details.version}`, uptime === undefined ? undefined : `Démarré il y a ${coarse(uptime)}`]}
        >
          <Button weight="primary" icon={Plus} onClick={() => open({ is: "newMachine", tab: "summary" })}>Nouvelle machine</Button>
        </PageHeader>
      }
    >
      {points.length > 0 && <Attentions points={points} open={open} />}
      {node && <HostUsage link={session.link} cluster={cluster} node={node} details={details} open={open} />}
      <MachineTable cluster={cluster} addresses={known.addresses} open={id => open({ is: "machine", id, tab: "summary" })} />
    </Page>
  );
}

function stateOf({ failure }: Known, cluster: Cluster): { text: string; tint: string } {
  if (failure) return { text: "Injoignable", tint: "var(--danger)" };
  return cluster.nodes.some(({ id }) => isStarting(cluster, id)) ? { text: "Démarrage en cours", tint: "var(--accent)" } : { text: "En ligne", tint: "var(--good)" };
}

const icons: Record<Attention["about"], LucideIcon> = { backup: CalendarX2, storage: HardDrive, memory: MemoryStick, task: ListTodo };

/** What deserves a look, each with the way to settle it. */
const Attentions = ({ points, open }: { points: Attention[]; open: (subject: Subject) => void }) => (
  <Block title="À surveiller">
    <Rows>
      {points.map(({ id, about, title, detail, remedy, place }) => (
        <ListRow key={id} icon={icons[about]} tint="var(--warning)" title={title} detail={detail}>
          <Button onClick={() => open(place)}>{remedy}</Button>
        </ListRow>
      ))}
    </Rows>
  </Block>
);
