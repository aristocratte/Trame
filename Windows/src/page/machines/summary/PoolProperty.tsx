import { Check, Layers } from "lucide-react";
import { useCallback, useEffect, useState } from "react";
import { NativeMenu } from "../../design/overlays.tsx";
import { Explanation } from "../../design/parts.tsx";
import type { Machine } from "../../proxmox/cluster.ts";
import { changePool, type Pool, readingPools } from "../../proxmox/pools.ts";
import { attempt } from "../../servers/link.ts";
import { explain } from "../../servers/refusal.ts";
import type { Session } from "../../servers/session.ts";
import { Property } from "./MachineSummary.tsx";

/** The pool the machine is in, and the way to another one. Nothing shows on a server that has none. */
export function PoolProperty({ session, machine }: { session: Session; machine: Machine }) {
  const [pools, setPools] = useState<Pool[]>([]), [refusal, setRefusal] = useState<string>();
  const load = useCallback(async () => {
    const answer = await attempt(() => readingPools(session.link));
    if ("value" in answer) setPools(answer.value);
  }, [session]);
  useEffect(() => void load(), [load, machine.id]);
  if (!pools.length) return null;

  const home = pools.find(pool => pool.machines.includes(machine.id));
  /** It leaves the one it was in by going to another. */
  const move = async (next: Pool | undefined) => {
    const pool = next ?? home;
    if (!pool || next?.id === home?.id) return;
    const answer = await attempt(() => changePool(session.link, pool, { ...pool, machines: next ? [...pool.machines, machine.id] : pool.machines.filter(id => id !== machine.id) }));
    setRefusal("refusal" in answer ? explain(answer.refusal) : undefined);
    await load();
  };
  const item = (title: string, pool: Pool | undefined) => ({ title, ...(pool?.id === home?.id ? { icon: Check } : {}), choose: () => void move(pool) });
  return (
    <div style={{ anchorName: "--pool" } as React.CSSProperties}>
      <Property icon={Layers} title="Pool" open={() => document.getElementById("pools")?.showPopover()}>
        {home?.id ?? <span style={{ color: "var(--secondary)" }}>Aucun</span>}
      </Property>
      <NativeMenu id="pools" anchor="--pool" families={[[item("Aucun", undefined)], pools.map(pool => item(pool.id, pool))]} />
      {refusal && <Explanation>{refusal}</Explanation>}
    </div>
  );
}
