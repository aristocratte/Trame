import { CalendarX2, HardDrive, ListTodo, type LucideIcon, MemoryStick, Plus, Server as Rack } from "lucide-react";
import { useState } from "react";
import { Button } from "../design/buttons.tsx";
import { Picker } from "../design/controls.tsx";
import { coarse } from "../design/format.ts";
import { Block, IconTile, ListRow, PageHeader, Rows } from "../design/parts.tsx";
import { HostCommands } from "../host/HostCommands.tsx";
import { chosenHost } from "../host/HostFrame.tsx";
import { RefusalNotice } from "../machines/marks.tsx";
import { type Cluster, isStarting } from "../proxmox/cluster.ts";
import { inAWord, wantsSignIn } from "../servers/refusal.ts";
import { useServers } from "../servers/servers.ts";
import type { Known, Session } from "../servers/session.ts";
import type { Subject } from "../shell/place.ts";
import { Page } from "../shell/Page.tsx";
import { useStore } from "../store.ts";
import { type Attention, attentions } from "./attention.ts";
import { CrowdBar } from "./CrowdBar.tsx";
import { HostNotesBlock } from "./HostNotesBlock.tsx";
import { HostUsage } from "./HostUsage.tsx";
import { MachineTable } from "./MachineTable.tsx";

/** A server as a whole: what deserves a look, what it has left, and its machines. */
export function OverviewPage({ session, known, cluster, open }: { session: Session; known: Known; cluster: Cluster; open: (subject: Subject) => void }) {
  const { connect } = useServers(), host = useStore(chosenHost), node = cluster.nodes.find(({ id }) => id === host) ?? cluster.nodes[0], details = node && known.hosts[node.id], state = stateOf(known, cluster), uptime = node?.load?.uptime;
  const [refusal, setRefusal] = useState<string>(), [chosen, setChosen] = useState<ReadonlySet<number>>(new Set()), crowd = cluster.machines.filter(({ id }) => chosen.has(id));
  const points = attentions(cluster, known.tasks, known.unplanned, Date.now() / 1000), choose = (id: number) => setChosen(new Set(chosen.has(id) ? [...chosen].filter(other => other !== id) : [...chosen, id]));
  return (
    <>
      <Page
        header={
          <PageHeader
            tile={<IconTile icon={Rack} tint={state.tint} side={42} />}
            title={session.server.name} state={state}
            facts={[details && `Proxmox VE ${details.version}`, uptime === undefined ? undefined : `Démarré il y a ${coarse(uptime)}`]}
          >
            {cluster.nodes.length > 1 && node && <Picker label="Serveur" value={node.id} choices={cluster.nodes.map(({ id }) => ({ value: id, title: id }))} set={chosenHost.set} />}
            {known.failure && wantsSignIn(known.failure)
              ? <Button weight="primary" onClick={() => connect(session.server)}>Se reconnecter</Button>
              : <Button weight="primary" icon={Plus} onClick={() => open({ is: "newMachine", tab: "summary" })}>Nouvelle machine</Button>}
            {node && <HostCommands session={session} cluster={cluster} node={node.id} refused={setRefusal} />}
          </PageHeader>
        }
      >
        {refusal && <RefusalNotice dismiss={() => setRefusal(undefined)}>{refusal}</RefusalNotice>}
        {points.length > 0 && <Attentions points={points} open={open} />}
        {node && <HostUsage link={session.link} cluster={cluster} node={node} details={details} open={open} />}
        <MachineTable cluster={cluster} addresses={known.addresses} chosen={chosen} choose={choose} open={id => open({ is: "machine", id, tab: "summary" })} />
        {node && <HostNotesBlock key={node.id} link={session.link} node={node.id} />}
      </Page>
      {crowd.length > 0 && <CrowdBar session={session} known={known} machines={crowd} leave={() => setChosen(new Set())} />}
    </>
  );
}

function stateOf({ failure }: Known, cluster: Cluster): { text: string; tint: string } {
  if (failure) return { text: inAWord(failure), tint: "var(--danger)" };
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
