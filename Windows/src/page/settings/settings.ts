import { type LucideIcon, Check, TriangleAlert, ZapOff } from "lucide-react";
import type { Appearance } from "../../bridge.ts";
import type { NewsKind } from "../news/news.ts";
import { remembered, Store } from "../store.ts";

// What is about the app rather than about a server.

export const appearance = remembered<Appearance>("appearance", "system");
/** Which news are told, until somebody turns one off. */
const unlessSilenced = (kind: NewsKind) => remembered<"on" | "off">(`news.${kind}`, "on");
export const told: Record<NewsKind, Store<"on" | "off">> = { done: unlessSilenced("done"), failure: unlessSilenced("failure"), outage: unlessSilenced("outage") };
export const newsWords: Record<NewsKind, { title: string; icon: LucideIcon }> = { done: { title: "Une tâche longue est terminée", icon: Check }, failure: { title: "Une tâche a échoué", icon: TriangleAlert }, outage: { title: "Une machine ou un serveur s’arrête", icon: ZapOff } };
/** Whether they are on show. */
export const isSetting = new Store(false);
