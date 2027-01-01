import * as v from "valibot";
import type { Link } from "../servers/link.ts";
import { Fields } from "./configuration/fields.ts";
import { number, text } from "./loose.ts";

/**
 * What a host does as it starts, how it is woken up, and when it takes memory back. Goes back with a change, so that Proxmox refuses it if it has been changed since.
 * @property delay seconds before the first machine starts: a storage on the network may need more time than the host @property wakeAddress of the network card that listens while the host is off, `bc:24:11:aa:bb:cc`. Empty when nobody can wake it
 * @property wakeInterface what sends the call, on the host that is on: `vmbr0`. Empty for the way out @property wakeBroadcast whom it is sent to. Empty for everybody @property memoryTarget the share of its memory, in percent, past which machines give some of theirs back
 */
export type HostStartup = { delay: number; wakeAddress: string; wakeInterface: string; wakeBroadcast: string; memoryTarget: number; digest: string | undefined };
const usualTarget = 80, path = (node: string) => ["nodes", node, "config"];
const Entry = v.object({ "startall-onboot-delay": v.nullish(number, 0), wakeonlan: v.nullish(text, ""), "ballooning-target": v.nullish(number, usualTarget), digest: v.nullish(text) });
export const readingStartup = (link: Link, node: string): Promise<HostStartup> => link.get(path(node), answer => {
  const entry = v.parse(Entry, answer), wake = Fields.read(entry.wakeonlan);
  return { delay: entry["startall-onboot-delay"], wakeAddress: wake.get("mac") ?? wake.get() ?? "", wakeInterface: wake.get("bind-interface") ?? "", wakeBroadcast: wake.get("broadcast-address") ?? "", memoryTarget: entry["ballooning-target"], digest: entry.digest ?? undefined };
});
export async function setStartup(link: Link, node: string, { delay, wakeAddress, wakeInterface, wakeBroadcast, memoryTarget, digest }: HostStartup): Promise<void> {
  const wake = wakeAddress && [`mac=${wakeAddress}`, wakeInterface && `bind-interface=${wakeInterface}`, wakeBroadcast && `broadcast-address=${wakeBroadcast}`].filter(Boolean).join(",");
  const options = { "startall-onboot-delay": delay ? String(delay) : "", wakeonlan: wake, "ballooning-target": memoryTarget === usualTarget ? "" : String(memoryTarget) }, usual = Object.entries(options).filter(([, value]) => !value).map(([name]) => name);
  await link.send("PUT", path(node), { ...Object.fromEntries(Object.entries(options).filter(([, value]) => value)), ...(usual.length ? { delete: usual.join(",") } : {}), ...(digest ? { digest } : {}) });
}
