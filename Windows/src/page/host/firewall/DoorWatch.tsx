import type { FirewallDesk } from "../../firewall/desk.ts";
import { writeRange } from "../../firewall/address.ts";
import { ClosingSheet } from "../../firewall/RulesBlock.tsx";
import type { ServerFirewallDesk } from "./desk.ts";

/** Asks before something shuts this computer out of its server. */
export function DoorWatch({ desk, watched }: { desk: ServerFirewallDesk; watched: FirewallDesk }) {
  const { visitor } = desk.doorstep;
  return <ClosingSheet desk={watched} title={visitor ? "Cet ordinateur ne pourra plus revenir" : "Cet ordinateur ne pourra peut-être plus revenir"} consequence={`Proxmox et Trame ne répondront plus ${visitor ? `à ${writeRange(visitor)}` : "qu’au réseau local et à ceux des règles"}.`} confirmation="Fermer quand même" rescue="Lui garder une porte" />;
}
