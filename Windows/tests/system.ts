import { Bare, given, merged } from "./beside.ts";
import { Refused } from "./walls.ts";

type Options = Record<string, string>;
type Begin = (type: string, id: string, log?: string[], lasts?: number) => string;
const day = 86_400, seconds = () => Date.now() / 1000, zoned = (time: number, zone: string) => new Date(time * 1000).toLocaleString("sv-SE", { timeZone: zone });

/** What runs on the server and what is set once: its services, its journal, its names, its clock, its certificate, its options. All invented. */
export class System {
  readonly #begin: Begin;
  #zone = "Europe/Paris";
  #dns: Options = { dns1: "192.168.1.1", dns2: "9.9.9.9", search: "lan" };
  #hosts = "127.0.0.1 localhost.localdomain localhost\n192.168.1.125 aris.lan aris\n\n# The following lines are desirable for IPv6 capable hosts\n::1 ip6-localhost ip6-loopback\n";
  #config: Options = { description: "Sous l’escalier, à côté de la box.\n" };
  #options: Options = { keyboard: "fr", "tag-style": "color-map=web:2563eb;base:16a34a", "registered-tags": "production" };
  #key = "";
  #hasOwn = false;
  #accounts: string[] = [];
  #proofs: Options[] = [{ plugin: "standalone", type: "standalone" }];
  #stopped = new Set(["corosync"]);
  #failed = new Set(["postfix"]);
  /** What has been written since it was started. */
  #written: [time: number, program: string, message: string][] = [];

  constructor(begin: Begin) {
    this.#begin = begin;
  }

  #lines(): [time: number, program: string, message: string][] {
    const now = seconds(), usual: [string, string][] = [["pvedaemon[1203]", "<root@pam> successful auth for user 'root@pam'"], ["pvestatd[1177]", "status update time (5.204 seconds)"], ["systemd[1]", "Starting apt-daily.service - Daily apt download activities..."], ["postfix/smtp[88121]", "connect to mail.example.org[203.0.113.9]:25: Connection timed out"], ["kernel", "vmbr0: port 3(veth109i0) entered forwarding state"], ["pvescheduler[1291]", "INFO: Finished Backup of VM 109 (00:06:28)"], ["CRON[90112]", "pam_unix(cron:session): session opened for user root(uid=0) by (uid=0)"], ["systemd[1]", "postfix@-.service: Failed with result 'exit-code'."], ["smartd[911]", "Device: /dev/nvme0n1, SMART Usage Attribute: no errors logged"]];
    const old = Array.from({ length: 240 }, (_, index): [number, string, string] => { const [program, message] = usual[index % usual.length]!; return [now - (240 - index) * 611, program, message]; });
    return [...old.slice(0, 90), [old[90]![0] - 20, "", "-- Boot 4b1d6a1f2c --"], ...old.slice(90), ...this.#written];
  }
  readonly #print = ([time, program, message]: [number, string, string]) => (program ? `${new Date(time * 1000).toLocaleString("en-US", { timeZone: this.#zone, month: "short" })} ${new Date(time * 1000).toLocaleString("en-US", { timeZone: this.#zone, day: "numeric" }).padStart(2)} ${zoned(time, this.#zone).slice(11)} aris ${program}: ${message}` : message);

  /** @param path after `/nodes/aris/` @returns nothing for what it does not know */
  ofNode(method: string, path: string, asked: URLSearchParams): unknown {
    const [part, name, order] = path.split("/");
    switch (part) {
      case "services": return this.#ofServices(name, order);
      case "journal": {
        const since = Number(asked.get("startcursor")?.match(/i=([0-9a-f]+)/)?.[1] ? Number.parseInt(asked.get("startcursor")!.match(/i=([0-9a-f]+)/)![1]!, 16) / 1000 : asked.get("since") ?? 0), until = Number(asked.get("until") ?? Number.MAX_SAFE_INTEGER), found = this.#lines().filter(([time]) => time > since + 0.001 && time < until).slice(asked.has("lastentries") ? -Number(asked.get("lastentries")) : 0), cursor = (time: number) => `s=4f2e;i=${Math.floor(time * 1000).toString(16)};b=9c1d;m=1a;t=6;x=2`;
        return new Bare(found.length ? [cursor(found[0]![0]), ...found.map(this.#print), cursor(found.at(-1)![0])] : []);
      }
      case "syslog": {
        const found = this.#lines().filter(([time, program]) => program.startsWith(asked.get("service")!) && zoned(time, this.#zone) >= (asked.get("since") ?? "") && zoned(time, this.#zone) < (asked.get("until") ?? "9")).slice(Number(asked.get("start") ?? 0));
        return found.length ? found.map((line, index) => ({ n: index + 1, t: this.#print(line) })) : [{ n: 1, t: "no content" }];
      }
      case "dns": return method === "GET" ? this.#dns : ((this.#dns = given(asked)), null);
      case "hosts": return method === "GET" ? { data: this.#hosts, digest: "0" } : ((this.#hosts = asked.get("data")!), null);
      case "time": return method === "GET" ? { time: Math.floor(seconds()) + 4, localtime: 0, timezone: this.#zone } : ((this.#zone = asked.get("timezone")!), null);
      case "config": return method === "GET" ? { ...this.#config, digest: "0" } : ((this.#config = merged(this.#config, asked)), null);
      case "status": return method === "POST" ? null : undefined;
      case "startall": case "stopall": return this.#begin(part, "");
      case "subscription": return this.#ofSubscription(method, asked);
      case "certificates": return this.#ofCertificates(method, name, asked);
      default: return undefined;
    }
  }
  #ofServices(name: string | undefined, order: string | undefined): unknown {
    if (name && order === "state") return { state: "running" };
    if (name) {
      (order === "stop" ? this.#stopped : new Set<string>()).add(name);
      if (order !== "stop") { this.#stopped.delete(name); this.#failed.delete(name); }
      this.#written.push([seconds(), "systemd[1]", `${order === "stop" ? "Stopped" : "Started"} ${name}.service.`]);
      return this.#begin(`srv${order}`, name);
    }
    const entry = (service: string, desc: string, more: object = {}) => ({ service, name: service, desc, state: this.#failed.has(service) ? "failed" : this.#stopped.has(service) ? "dead" : "running", "active-state": this.#failed.has(service) ? "failed" : this.#stopped.has(service) ? "inactive" : "active", "unit-state": "enabled", ...more });
    return [entry("chrony", "chrony, an NTP client/server"), entry("corosync", "Corosync Cluster Engine"), entry("cron", "Regular background program processing daemon"), entry("ksmtuned", "Kernel Samepage Merging (KSM) Tuning Daemon"), entry("postfix", "Postfix Mail Transport Agent"), entry("proxmox-firewall", "Proxmox nftables firewall"), entry("pve-cluster", "The Proxmox VE cluster filesystem"), entry("pve-firewall", "Proxmox VE firewall"), entry("pvedaemon", "PVE API Daemon"), entry("pveproxy", "PVE API Proxy Server"), entry("pvescheduler", "Proxmox VE scheduler"), entry("pvestatd", "PVE Status Daemon"), entry("spiceproxy", "PVE SPICE Proxy Server"), entry("sshd", "OpenBSD Secure Shell server"), entry("syslog", "syslog.service", { state: "dead", "active-state": "inactive", "unit-state": "not-found" }), entry("systemd-journald", "Journal Service", { "unit-state": "static" }), entry("tailscaled", "Tailscale node agent")];
  }
  #ofSubscription(method: string, asked: URLSearchParams): unknown {
    if (method === "PUT") {
      if (asked.get("key")?.endsWith("0000000000")) throw new Refused("Invalid Server ID");
      this.#key = asked.get("key")!;
    }
    if (method === "DELETE") this.#key = "";
    return method !== "GET" ? null : this.#key ? { status: "active", productname: "Proxmox VE Community Subscription 1 CPU/year", key: this.#key, nextduedate: "2027-09-01", message: "Ok" } : { status: "notfound", message: "There is no subscription key" };
  }
  #ofCertificates(method: string, part: string | undefined, asked: URLSearchParams): unknown {
    if (part === "info") {
      const own = { filename: "pveproxy-ssl.pem", subject: "/CN=pve.example.org", issuer: "/C=US/O=Let's Encrypt/CN=R11", san: ["pve.example.org"], notafter: seconds() + 82 * day };
      return [{ filename: "pve-root-ca.pem", subject: "/CN=Proxmox Virtual Environment/OU=1a2b/O=PVE Cluster Manager CA", issuer: "/CN=Proxmox Virtual Environment/OU=1a2b/O=PVE Cluster Manager CA", san: [], notafter: seconds() + 3_300 * day }, { filename: "pve-ssl.pem", subject: "/OU=PVE Cluster Node/O=Proxmox Virtual Environment/CN=aris.lan", issuer: "/CN=Proxmox Virtual Environment/OU=1a2b/O=PVE Cluster Manager CA", san: ["127.0.0.1", "localhost", "192.168.1.125", "aris", "aris.lan"], notafter: seconds() + 402 * day }, ...(this.#hasOwn ? [own] : [])];
    }
    if (part === "custom") return asked.has("certificates") && !asked.get("certificates")!.includes("BEGIN") ? undefined : ((this.#hasOwn = method === "POST"), null);
    this.#hasOwn = method !== "DELETE";
    return this.#begin(method === "POST" ? "acmenewcert" : method === "PUT" ? "acmerenew" : "acmerevoke", "");
  }

  /** @param path after `/cluster/` @returns nothing for what it does not know */
  ofCluster(method: string, path: string, asked: URLSearchParams): unknown {
    if (path === "options") {
      if (method === "PUT") return (this.#options = merged(this.#options, asked)), null;
      const taken = Object.entries(this.#options).map(([name, value]) => [name, ["tag-style", "bwlimit", "next-id", "migration", "user-tag-access", "webauthn"].includes(name) ? Object.fromEntries(value.split(",").map(part => part.split("="))) : name === "registered-tags" ? value.split(";") : value]);
      return { ...Object.fromEntries(taken), "allowed-tags": ["web", "base"], digest: "0" };
    }
    const [area, part, name] = path.split("/");
    if (area !== "acme") return undefined;
    switch (part) {
      case "directories": return [{ name: "Let's Encrypt V2", url: "https://acme-v02.api.letsencrypt.org/directory" }, { name: "Let's Encrypt V2 Staging", url: "https://acme-staging-v02.api.letsencrypt.org/directory" }];
      case "meta": return asked.get("directory")!.includes("letsencrypt") ? { termsOfService: "https://letsencrypt.org/documents/LE-SA-v1.5.pdf" } : { termsOfService: "https://acme.example.org/terms", externalAccountRequired: true };
      case "account": {
        if (method === "GET") return this.#accounts.map(name => ({ name }));
        if (method === "POST") this.#accounts.push(asked.get("name")!);
        if (method === "DELETE") this.#accounts = this.#accounts.filter(own => own !== name);
        return this.#begin("acmeregister", "");
      }
      case "plugins": {
        if (method === "GET") return this.#proofs;
        if (method === "POST") { const { id, ...own } = given(asked); this.#proofs.push({ plugin: id!, ...own }); }
        else this.#proofs = this.#proofs.flatMap(own => (own.plugin !== name ? [own] : method === "DELETE" ? [] : [merged(own, asked)]));
        return null;
      }
      case "challenge-schema": return [{ id: "standalone", name: "standalone", type: "standalone", schema: {} }, { id: "cf", name: "Cloudflare Managed DNS", type: "dns", schema: { fields: { CF_Token: { description: "API token" }, CF_Account_ID: { description: "Account ID" } } } }, { id: "ovh", name: "OVH", type: "dns", schema: { fields: { OVH_AK: { description: "Application Key" }, OVH_AS: { description: "Application Secret" }, OVH_CK: { description: "Consumer Key" } } } }, { id: "acmedns", name: "acmedns", type: "dns", schema: {} }];
      default: return undefined;
    }
  }
}
