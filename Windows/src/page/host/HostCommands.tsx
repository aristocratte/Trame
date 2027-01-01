import { Sunrise } from "lucide-react";
import { useState } from "react";
import { Anchored, MoreMenu, type Question, QuestionPopover } from "../design/overlays.tsx";
import type { Cluster } from "../proxmox/cluster.ts";
import { wakeHost } from "../proxmox/power.ts";
import { attempt } from "../servers/link.ts";
import { explain } from "../servers/refusal.ts";
import type { Session } from "../servers/session.ts";
import { commandObstacle, commandQuestion, type HostCommand, hostCommands, machinesOn, perform } from "./commands.ts";

/** What can be done to a host as a whole, in the header of its page. One press never turns anything off. @param refused why Proxmox would not, nothing once something else is asked */
export function HostCommands({ session, cluster, node: id, refused }: { session: Session; cluster: Cluster; node: string; refused: (reason: string | undefined) => void }) {
  const [question, ask] = useState<Question>(), node = cluster.nodes.find(node => node.id === id), machines = machinesOn(cluster.machines, id), asleep = cluster.nodes.filter(({ load }) => !load);
  if (!node) return null;
  const run = async (request: () => Promise<unknown>) => {
    refused(undefined);
    const answer = await attempt(request);
    if ("refusal" in answer) refused(explain(answer.refusal));
    await session.refresh();
  };
  const item = (command: HostCommand) => { const { title, icon } = hostCommands[command], obstacle = commandObstacle(command, node, machines); return { title: `${title}…`, icon, isOff: !!obstacle, help: obstacle, choose: () => ask({ ...commandQuestion(command, id, machines), confirmation: title, isHarmless: command === "startMachines", perform: () => void run(() => perform(command, session.link, id, machines)) }) }; };
  return (
    <Anchored>
      {(anchor, hook) => (
        <span style={hook}>
          <MoreMenu label={`Actions sur ${id}`} families={[[item("startMachines"), item("shutDownMachines")], [item("restart"), item("shutDown")], asleep.map(other => ({ title: `Réveiller ${other.id}`, icon: Sunrise, choose: () => void run(() => wakeHost(session.link, other.id)) }))]} />
          <QuestionPopover anchor={anchor} question={question} close={() => ask(undefined)} />
        </span>
      )}
    </Anchored>
  );
}
