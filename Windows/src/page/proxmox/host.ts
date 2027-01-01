import * as v from "valibot";
import type { Usage } from "./cluster.ts";
import { number, text } from "./loose.ts";

/** What a host is made of. */
export type HostDetails = {
  /** `8.4.21` */
  version: string;
  /** `6.8.12-4-pve` */
  kernel: string;
  processor: { name: string; cores: number; threads: number };
  /** Over the last 1, 5 and 15 minutes. */
  load: number[];
  swap: Usage;
};

const Status = v.object({
  pveversion: text,
  "current-kernel": v.nullish(v.object({ release: v.nullish(text) })),
  kversion: v.nullish(text, ""),
  cpuinfo: v.object({ model: text, cpus: number, cores: v.nullish(number), sockets: v.nullish(number, 1) }),
  loadavg: v.array(number),
  swap: v.object({ used: number, total: number }),
});

export function readHost(status: unknown): HostDetails {
  const { pveversion, "current-kernel": kernel, kversion, cpuinfo, loadavg, swap } = v.parse(Status, status);
  return {
    // `pve-manager/8.4.21/2606ac850d46da29`
    version: pveversion.split("/")[1] ?? pveversion,
    // Older hosts only have a sentence: `Linux 6.8.12-4-pve #1 SMP …`
    kernel: kernel?.release ?? kversion.split(" ")[1] ?? "",
    processor: {
      // `Intel Core i5-10500T`, without what every model says.
      name: cpuinfo.model.replace(/\((R|TM)\)/g, "").replace(/ (CPU|\d+-Core Processor).*$/, ""),
      // Proxmox counts those of one socket.
      cores: (cpuinfo.cores ?? cpuinfo.cpus) * cpuinfo.sockets,
      threads: cpuinfo.cpus,
    },
    load: loadavg,
    swap,
  };
}

/** `8.4.21` is not at least `9.1`. Without a version, nothing new is offered. */
export const isAtLeast = (version: string | undefined, wanted: string): boolean => version !== undefined && new Intl.Collator("en", { numeric: true }).compare(version, wanted) >= 0;
