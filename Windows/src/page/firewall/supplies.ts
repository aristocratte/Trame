import { useEffect, useState } from "react";
import { type Group, readingGroups, readingMacros } from "../proxmox/firewall.ts";
import { attempt, type Link } from "../servers/link.ts";
import { type Service, servicesOf, usualServices } from "./services.ts";

/** What rules can be made of, whatever they protect: the ready-made services, and the groups of the server. */
export function useSupplies(link: Link): { services: Service[]; groups: Group[]; reload: () => Promise<void> } {
  const [services, setServices] = useState(usualServices), [groups, setGroups] = useState<Group[]>([]);
  const reload = async () => {
    const answer = await attempt(() => readingGroups(link));
    if ("value" in answer) setGroups(answer.value);
  };
  useEffect(() => {
    void reload();
    void attempt(() => readingMacros(link)).then(answer => "value" in answer && answer.value.length && setServices(servicesOf(answer.value)));
  }, [link]);
  return { services, groups, reload };
}
