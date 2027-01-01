import { ChevronDown, ChevronUp } from "lucide-react";
import type { CSSProperties, ReactNode } from "react";
import { amount, amountOf, number, percent } from "../design/format.ts";
import { Gauge } from "../design/Gauge.tsx";
import { Block, IconTile, Rows } from "../design/parts.tsx";
import { type Cluster, loadOf, type Machine } from "../proxmox/cluster.ts";
import { remembered, useStore } from "../store.ts";
import { machineIcon, reference, standing } from "../words/machines.ts";
import { type Column, sorted } from "./order.ts";
import styles from "./overview.module.css";

const titles: Record<Column, string> = { reference: "Machine", state: "État", processor: "Processeur", memory: "Mémoire", disk: "Disque", address: "Adresse" };
const columns = Object.keys(titles) as Column[];

const order = remembered<Column>("machines.order", "reference"), direction = remembered<"up" | "down">("machines.direction", "up");

/** The largest consumers are what people sort for. */
const startsDown = new Set<Column>(["processor", "memory", "disk"]);

function sortBy(column: Column): void {
  direction.set(order.get() === column ? (direction.get() === "up" ? "down" : "up") : startsDown.has(column) ? "down" : "up");
  order.set(column);
}

/** Every machine of a server on one line each. A click opens it, a click on a heading sorts. */
export function MachineTable({ cluster, addresses, open }: { cluster: Cluster; addresses: Record<number, string[]>; open: (machine: number) => void }) {
  const column = useStore(order), way = useStore(direction), Arrow = way === "up" ? ChevronUp : ChevronDown;
  return (
    <Block title="Machines" count={cluster.machines.length}>
      <div className={styles.table}>
        <div className={styles.heads}>
          {columns.map(id => (
            <button key={id} type="button" aria-pressed={id === column} title={`Trier par ${titles[id].toLowerCase()}`} onClick={() => sortBy(id)}>
              {titles[id]}
              <Arrow size={12} strokeWidth={2.5} aria-hidden />
            </button>
          ))}
        </div>
        <Rows>
          {sorted(cluster.machines, column, way, addresses).map(machine => (
            <MachineRow key={machine.id} machine={machine} cluster={cluster} address={addresses[machine.id]?.[0]} open={() => open(machine.id)} />
          ))}
        </Rows>
      </div>
    </Block>
  );
}

function MachineRow({ machine, cluster, address, open }: { machine: Machine; cluster: Cluster; address: string | undefined; open: () => void }) {
  const { limits } = machine, load = loadOf(machine), { text, tint } = standing(machine, cluster);
  // A machine Proxmox has yet to look at has no limits.
  const limit = (value: number, words: (value: number) => string) => <span className={styles.faint}>{value > 0 ? words(value) : "–"}</span>;
  return (
    <button type="button" className={styles.machine} onClick={open}>
      <span className={styles.who}>
        <IconTile icon={machineIcon(machine)} tint={tint} />
        <span>
          <b>{machine.name}</b>
          <small>{reference(machine)}</small>
        </span>
      </span>
      <span className={tint ? "" : styles.faint} style={{ color: tint }}>{text}</span>
      {load ? <Measure room={44} share={load.processor} color="var(--processor)">{percent(load.processor)}</Measure> : limit(limits.cores, cores => `${number(cores)} cœur${cores > 1 ? "s" : ""}`)}
      {load ? <Measure room={100} share={limits.memory ? load.memory / limits.memory : 0} color="var(--memory)">{amountOf(load.memory, limits.memory)}</Measure> : limit(limits.memory, amount)}
      {load?.disk === undefined ? limit(limits.disk, amount) : <span>{amountOf(load.disk, limits.disk)}</span>}
      <span className={styles.faint}>{address}</span>
    </button>
  );
}

const Measure = ({ room, share, color, children }: { room: number; share: number; color: string; children: ReactNode }) => (
  <span className={styles.measure} style={{ "--room": `${room}px` } as CSSProperties}>
    <span>{children}</span>
    <Gauge reading={Math.min(1, share)} color={color} height={9} />
  </span>
);
