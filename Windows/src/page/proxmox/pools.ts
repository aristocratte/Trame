import * as v from "valibot";
import { filled } from "../machines/jobs.ts";
import type { Link } from "../servers/link.ts";
import { number, text } from "./loose.ts";

/** Machines and storages put together, to give rights on all of them at once. */
export type Pool = { id: string; comment: string; machines: number[]; storages: string[] };

const Names = v.array(v.object({ poolid: text }));
const Members = v.object({ comment: v.nullish(text, ""), members: v.nullish(v.array(v.object({ type: v.nullish(text), vmid: v.nullish(number), storage: v.nullish(text) })), []) });

export async function readingPools(link: Link): Promise<Pool[]> {
  const names = await link.get(["pools"], answer => v.parse(Names, answer));
  return Promise.all(names.map(async ({ poolid }) => {
    const { comment, members } = await link.get(["pools"], answer => v.parse(v.tuple([Members]), answer)[0], { poolid });
    return { id: poolid, comment: comment.trim(), machines: members.flatMap(({ vmid }) => vmid ?? []).sort((a, b) => a - b), storages: members.flatMap(({ type, storage }) => (type === "storage" && storage ? [storage] : [])).sort() };
  }));
}

/** What is put in, then what is taken out: Proxmox does one at a time. A machine leaves the pool it was in for the new one. */
export async function changePool(link: Link, old: Pool, next: Pool): Promise<void> {
  const added = <Item>(from: Item[], to: Item[]) => to.filter(item => !from.includes(item)).join(",");
  const entering = { vms: added(old.machines, next.machines), storage: added(old.storages, next.storages) }, leaving = { vms: added(next.machines, old.machines), storage: added(next.storages, old.storages) };
  if (entering.vms || entering.storage || old.comment !== next.comment) await link.send("PUT", ["pools"], { poolid: next.id, comment: next.comment, ...filled({ ...entering, "allow-move": !!entering.vms }) });
  if (leaving.vms || leaving.storage) await link.send("PUT", ["pools"], { poolid: next.id, delete: "1", ...filled(leaving) });
}

export const addPool = async (link: Link, pool: Pool): Promise<void> => {
  await link.send("POST", ["pools"], { poolid: pool.id, ...filled({ comment: pool.comment }) });
  if (pool.machines.length || pool.storages.length) await changePool(link, { ...pool, machines: [], storages: [] }, pool);
};

/** Only an empty one can go. */
export async function removePool(link: Link, pool: Pool): Promise<void> {
  if (pool.machines.length || pool.storages.length) await changePool(link, pool, { ...pool, machines: [], storages: [] });
  await link.send("DELETE", ["pools"], { poolid: pool.id });
}
