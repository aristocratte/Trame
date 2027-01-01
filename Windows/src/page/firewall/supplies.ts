import { useEffect, useState } from "react";
import { type Group, readingGroups, readingMacros } from "../proxmox/firewall.ts";
import { attempt, type Link } from "../servers/link.ts";
import { type Service, servicesOf, usualServices } from "./services.ts";

/** The ready-made services the server knows. */
export function useServices(link: Link): Service[] {
  const [services, setServices] = useState(usualServices);
  useEffect(() => void attempt(() => readingMacros(link)).then(answer => "value" in answer && answer.value.length && setServices(servicesOf(answer.value))), [link]);
  return services;
}

/** What rules can be made of in front of a machine: those services, and the groups of the server. */
export function useSupplies(link: Link): { services: Service[]; groups: Group[] } {
  const services = useServices(link), [groups, setGroups] = useState<Group[]>([]);
  useEffect(() => void attempt(() => readingGroups(link)).then(answer => "value" in answer && setGroups(answer.value)), [link]);
  return { services, groups };
}
