import * as v from "valibot";
import type { Link } from "../servers/link.ts";
import { flag, number, text } from "./loose.ts";
import { type Options, optionsBetween, optionsFrom } from "./options.ts";

/** @property organisation `proxmox` when it is empty, like `bucket` @property prefix between the address and what InfluxDB answers to, behind a proxy @property requestSize bytes in one request, 25 000 000 when it is not set */
export type Influx = { transport: "http" | "https" | "udp"; organisation: string; bucket: string; prefix: string; checksCertificate: boolean; requestSize: number | null };
export const transports = ["http", "https", "udp"] as const;
/** `other`: one this app does not set, `opentelemetry`. */
export type MetricKind = { is: "influxdb"; influx: Influx } | { is: "graphite"; isTCP: boolean; /** `proxmox` when it is empty. */ path: string } | { is: "other"; type: string };
export const newInflux = (): MetricKind => ({ is: "influxdb", influx: { transport: "http", organisation: "", bucket: "", prefix: "", checksCertificate: true, requestSize: null } });
/** A database the server sends its figures to every ten seconds: load, memory, traffic and disks of the hosts, the machines and the storages. @property packetSize bytes in a packet, 1500 when it is not set @property patience seconds it is waited for, 1 when it is not set */
export type MetricServer = { id: string; isOn: boolean; server: string; port: number; kind: MetricKind; packetSize: number | null; patience: number | null };

const root = ["cluster", "metrics", "server"], maybe = v.nullish(text, ""), count = v.nullish(number, null);
const Entry = v.object({
  type: text, server: text, port: number, disable: v.nullish(flag, false), mtu: count, timeout: count, influxdbproto: maybe, organization: maybe, bucket: maybe, "api-path-prefix": maybe, "verify-certificate": v.nullish(flag, true), "max-body-size": count, proto: maybe, path: maybe,
});
function readServer(id: string, answer: unknown): MetricServer {
  const entry = v.parse(Entry, answer);
  const kind: MetricKind = entry.type === "graphite" ? { is: "graphite", isTCP: entry.proto === "tcp", path: entry.path } : entry.type !== "influxdb" ? { is: "other", type: entry.type }
    // What Proxmox does when nothing is said.
    : { is: "influxdb", influx: { transport: transports.find(name => name === entry.influxdbproto) ?? "udp", organisation: entry.organization, bucket: entry.bucket, prefix: entry["api-path-prefix"], checksCertificate: entry["verify-certificate"], requestSize: entry["max-body-size"] } };
  return { id, isOn: !entry.disable, server: entry.server, port: entry.port, kind, packetSize: entry.mtu, patience: entry.timeout };
}
export async function readingMetrics(link: Link): Promise<MetricServer[]> {
  const names = await link.get(root, answer => v.parse(v.array(v.object({ id: text })), answer).map(({ id }) => id));
  return Promise.all(names.map(id => link.get([...root, id], answer => readServer(id, answer))));
}
function optionsOf({ server, port, isOn, packetSize, patience, kind }: MetricServer): Options {
  const own = kind.is === "influxdb" ? { influxdbproto: kind.influx.transport, organization: kind.influx.organisation, bucket: kind.influx.bucket, "api-path-prefix": kind.influx.prefix, "verify-certificate": kind.influx.checksCertificate ? "" : "0", "max-body-size": kind.influx.requestSize } : kind.is === "graphite" ? { proto: kind.isTCP ? "tcp" : "udp", path: kind.path } : {};
  return optionsFrom({ server, port, disable: isOn ? "" : "1", mtu: packetSize, timeout: patience, ...own });
}
const hasToken = ({ kind }: MetricServer) => kind.is === "influxdb" && kind.influx.transport !== "udp", secretsOf = (server: MetricServer, token: string): Record<string, string> => (hasToken(server) ? { token } : {});
/** Proxmox tries it first, and keeps nothing when nobody answers. @param token of InfluxDB, over HTTP. Empty when it asks for none */
export const addMetrics = async (link: Link, server: MetricServer, token: string): Promise<void> => void (await link.send("POST", [...root, server.id], { type: server.kind.is === "other" ? server.kind.type : server.kind.is, ...optionsBetween({}, optionsOf(server), secretsOf(server, token)) }));
/** @param token empty to leave the one there is */
export async function changeMetrics(link: Link, old: MetricServer, server: MetricServer, token = ""): Promise<void> {
  const change = optionsBetween(optionsOf(old), optionsOf(server), secretsOf(server, token), true), gone = [...(typeof change.delete === "string" ? [change.delete] : []), ...(hasToken(old) && !hasToken(server) ? ["token"] : [])];
  if (!Object.keys(change).length && !gone.length) return;
  // Proxmox asks for these two every time, changed or not.
  await link.send("PUT", [...root, old.id], { ...change, server: server.server, port: String(server.port), ...(gone.length ? { delete: gone.join(",") } : {}) });
}
export const removeMetrics = async (link: Link, id: string): Promise<void> => void (await link.send("DELETE", [...root, id]));
