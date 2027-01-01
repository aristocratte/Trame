import { ArrowLeftRight, Cpu, Gauge as Dial, Grid3x3, HardDrive, Package, Power, SquareTerminal } from "lucide-react";
import { useState } from "react";
import { Button } from "../design/buttons.tsx";
import { amount, amountOf, coarse, percent, twoDigits } from "../design/format.ts";
import { Gauge } from "../design/Gauge.tsx";
import { Block, Fact, ListRow, Rows } from "../design/parts.tsx";
import { HistoryBlock } from "../history/HistoryBlock.tsx";
import { useHistory } from "../history/history.ts";
import type { Metric } from "../history/metric.ts";
import { readingHostHistory } from "../proxmox/calls.ts";
import { type Cluster, free, isTight, type Node, share } from "../proxmox/cluster.ts";
import type { Span } from "../proxmox/history.ts";
import type { HostDetails } from "../proxmox/host.ts";
import type { Link } from "../servers/link.ts";
import { remembered, useStore } from "../store.ts";
import type { Subject } from "../shell/place.ts";
import { figure, roomsOf } from "./figure.ts";
import { KeyFigures } from "./KeyFigure.tsx";
import styles from "./overview.module.css";

const chosen = remembered<Metric>("overview.metric", "processor");

/** What a host has left, now and over time, and what it is made of. The figure chosen is drawn below. */
export function HostUsage({ link, cluster, node, details, open }: { link: Link; cluster: Cluster; node: Node; details: HostDetails | undefined; open: (subject: Subject) => void }) {
  const metric = useStore(chosen), [span, setSpan] = useState<Span>("hour"), history = useHistory(`${link.server} ${node.id}`, asked => readingHostHistory(link, node.id, asked), span), now = Date.now() / 1000;
  return (
    <>
      <KeyFigures figureOf={metric => figure(metric, node, cluster, history.lastHour, now)} chosen={metric} choose={chosen.set} />
      <div className={styles.columns}>
        {metric === "disk" ? <Rooms cluster={cluster} node={node} open={open} /> : <HistoryBlock metric={metric} history={history} span={span} chooseSpan={setSpan} />}
        <HostFacts node={node} details={details} />
      </div>
    </>
  );
}

/** Proxmox does not measure how the disks of a host fill up as a whole: each of its storages does. */
const Rooms = ({ cluster, node, open }: { cluster: Cluster; node: Node; open: (subject: Subject) => void }) => (
  <Block title="Disque">
    <Rows>
      {roomsOf(cluster, node).map(({ id, name, usage }) => (
        <ListRow key={id} icon={HardDrive} title={name} detail={usage ? `${amount(free(usage))} libres sur ${amount(usage.total)}` : "Absent"}>
          {usage && (
            <>
              <div className={styles.room}>
                <Gauge reading={share(usage)} color={isTight(usage) ? "var(--warning)" : "var(--disk)"} />
              </div>
              <span className={styles.share}>{percent(share(usage))}</span>
            </>
          )}
          <Button onClick={() => open({ is: "storage", id })}>Ouvrir</Button>
        </ListRow>
      ))}
    </Rows>
  </Block>
);

/** What a host is. */
const HostFacts = ({ node, details }: { node: Node; details: HostDetails | undefined }) => (
  <Block title="Hôte">
    <dl>
      {details && (
        <>
          <Fact icon={Cpu} title="Processeur">{details.processor.name}</Fact>
          <Fact icon={Grid3x3} title="Cœurs">{`${details.processor.cores}, soit ${details.processor.threads} threads`}</Fact>
          <Fact icon={Dial} title="Charge" help={`Sur 1, 5 et 15 minutes. Au-delà de ${details.processor.threads}, des programmes attendent leur tour.`}>{details.load.map(twoDigits).join("\u2003")}</Fact>
          <Fact icon={ArrowLeftRight} title="Swap">{amountOf(details.swap.used, details.swap.total)}</Fact>
          <Fact icon={SquareTerminal} title="Noyau">{details.kernel}</Fact>
          <Fact icon={Package} title="Proxmox">{`VE ${details.version}`}</Fact>
        </>
      )}
      {node.load && <Fact icon={Power} title="Allumé">{`Depuis ${coarse(node.load.uptime)}`}</Fact>}
    </dl>
  </Block>
);
