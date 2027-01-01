import { isIPv4, isIPv6 } from "node:net";

/** Only parsing makes one. */
export type Address = { readonly host: string; readonly port: number };

export const usualPort = 8006;

/** Takes what people paste: `192.168.1.10`, `pve.lan:8006`, `https://pve.lan:8006/#v1`, `[fd00::1]`. */
export function parseAddress(input: string): Address | undefined {
  const text = input.trim().replace(/^[a-z][a-z0-9+.-]*:\/\//i, "").replace(/[/?#].*$/s, "");
  // Brackets keep the colons of an IPv6 address apart from the one before a port.
  const match = (isIPv6(text) ? `[${text}]` : text).match(/^(\[[^\]]+\]|[^:[\]]+)(?::(\d+))?$/);
  const host = match?.[1] === undefined ? undefined : canonicalHost(match[1]);
  const port = match?.[2] === undefined ? usualPort : Number(match[2]);
  return host && port >= 1 && port <= 65_535 ? { host, port } : undefined;
}

function canonicalHost(text: string): string | undefined {
  if (text.startsWith("[")) {
    const inside = text.slice(1, -1).toLowerCase();
    return isIPv6(inside) ? inside : undefined;
  }
  const name = text.toLowerCase();
  // `192.168.1` would be completed into another address: whatever ends in a number has to be a whole one.
  if (/^(?:.*\.)?\d+$/.test(name)) return isIPv4(name) ? name : undefined;
  return /^[a-z0-9_-]+(?:\.[a-z0-9_-]+)*$/.test(name) ? name : undefined;
}

/** `host`, or `host:port` when the port is another one. */
export function displayName({ host, port }: Address): string {
  return port === usualPort ? host : `${host.includes(":") ? `[${host}]` : host}:${port}`;
}
