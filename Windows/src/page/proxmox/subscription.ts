import * as v from "valibot";
import { attempt, type Link } from "../servers/link.ts";
import { text } from "./loose.ts";

/** `notfound`: never asked for, or taken away. `new`: the key is there, and has not been checked yet. */
const states = ["active", "notfound", "new", "expired", "suspended", "invalid"] as const;
/** What Proxmox is paid for on a host: the sources of the enterprise, and help. @property product `Proxmox VE Community Subscription 1 CPU/year` @property key `pve1c-0123456789` @property ends `2027-09-01` @property message what the shop said last, in its own words */
export type Subscription = { state: (typeof states)[number]; product: string | undefined; key: string | undefined; ends: string | undefined; message: string | undefined };
/** The number of processors, the level, and the number itself. */
export const isSubscriptionKey = (key: string): boolean => /^pve[1248][cbsp]-[0-9a-f]{10}$/.test(key);

const path = (node: string) => ["nodes", node, "subscription"], maybe = v.nullish(text);
export const readingSubscription = (link: Link, node: string): Promise<Subscription> => link.get(path(node), answer => {
  const { status, productname, key, nextduedate, message } = v.parse(v.object({ status: text, productname: maybe, key: maybe, nextduedate: maybe, message: maybe }), answer);
  return { state: states.find(state => state === status.toLowerCase()) ?? "invalid", product: productname ?? undefined, key: key ?? undefined, ends: nextduedate ?? undefined, message: message ?? undefined };
});
/** Whether it is in order. Nothing when nobody can tell. */
export async function hasSubscription(link: Link, node: string): Promise<boolean | undefined> {
  const answer = await attempt(() => readingSubscription(link, node));
  return "value" in answer ? answer.value.state === "active" : undefined;
}
/** The host shows it to the shop of Proxmox at once. */
export const setSubscriptionKey = async (link: Link, node: string, key: string): Promise<void> => void (await link.send("PUT", path(node), { key }));
/** Asks the shop again, even if it was asked today. */
export const checkSubscription = async (link: Link, node: string): Promise<void> => void (await link.send("POST", path(node), { force: "1" }));
export const removeSubscription = async (link: Link, node: string): Promise<void> => void (await link.send("DELETE", path(node)));
