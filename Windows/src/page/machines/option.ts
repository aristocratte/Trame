import type { LucideIcon } from "lucide-react";
import type { Setting } from "../proxmox/configuration/configuration.ts";

/** Something that can be set: how it is called, and how it is found. */
export type Option<Value = unknown> = {
  setting: Setting<Value>;
  title: string;
  icon: LucideIcon;
  /** Other words people look for: its name in Proxmox, in English, what it is for. */
  keywords?: string;
};
/** Whatever it sets: a setting both reads and writes its value, and no narrower type holds them all. */
export type AnyOption = Option<any>;
export const option = <Value,>(setting: Setting<Value>, title: string, icon: LucideIcon, keywords = ""): Option<Value> => ({ setting, title, icon, keywords });
