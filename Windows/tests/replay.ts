import { execFileSync } from "node:child_process";
import { X509Certificate } from "node:crypto";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { createServer } from "node:https";
import type { AddressInfo } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { recorded } from "./recorded.ts";

/** A Proxmox played on this computer, behind a certificate it has signed itself: real answers, and nobody's password. */
export type Replay = { port: number; fingerprint: string; seen: { method: string; path: string; body: string }[]; tokens: Map<string, string>; close: () => Promise<void> };

export const password = "pas-un-vrai-mot-de-passe", code = "123456";

export async function replay(port = 0): Promise<Replay> {
  const folder = mkdtempSync(join(tmpdir(), "trame-"));
  const [key, cert] = [join(folder, "key.pem"), join(folder, "cert.pem")];
  execFileSync("openssl", ["req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1", "-nodes", "-keyout", key, "-out", cert, "-days", "2", "-subj", "/CN=aris.lan"], { stdio: "ignore" });
  const identity = { key: readFileSync(key), cert: readFileSync(cert) };
  rmSync(folder, { recursive: true });

  const seen: Replay["seen"] = [], tokens = new Map<string, string>();
  const server = createServer(identity, (request, answer) => {
    const pieces: Buffer[] = [];
    request.on("data", (piece: Buffer) => pieces.push(piece));
    request.on("end", () => {
      const url = new URL(request.url ?? "/", "https://replay"), body = Buffer.concat(pieces).toString(), path = decodeURIComponent(url.pathname.replace("/api2/extjs", "")), method = request.method ?? "";
      seen.push({ method, path, body });
      const give = (data: unknown) => answer.writeHead(200, { "Content-Type": "application/json" }).end(JSON.stringify({ success: 1, data }));
      const refuse = (status: number, message: string) => answer.writeHead(200).end(JSON.stringify({ success: 0, status, message, data: null }));
      if (path === "/access/domains") return give([{ realm: "pve", comment: "Proxmox VE authentication server" }, { realm: "maison", comment: "Annuaire" }, { realm: "pam", comment: "Linux PAM" }]);
      if (path === "/access/ticket") return ticket(new URLSearchParams(body), give, refuse);

      const session = request.headers.cookie?.match(/PVEAuthCookie=([^;]+)/)?.[1], token = request.headers.authorization?.match(/^PVEAPIToken=([^=]+)=(.+)$/);
      const isIn = session !== undefined ? decodeURIComponent(session) === "PVE:root@pam:in" && (method === "GET" || request.headers.csrfpreventiontoken === "csrf") : token && tokens.get(token[1] ?? "") === token[2];
      if (!isIn) return answer.writeHead(401, "No ticket").end();

      const own = path.match(/^\/access\/users\/([^/]+)\/token(?:\/(.+))?$/);
      if (own) {
        const id = `${own[1]}!${own[2]}`;
        if (method === "GET") return give([...tokens.keys()].map(known => ({ tokenid: known.split("!")[1] })));
        if (method === "DELETE") {
          tokens.delete(id);
          return give(null);
        }
        tokens.set(id, crypto.randomUUID());
        return give({ "full-tokenid": id, value: tokens.get(id) });
      }
      const answers = reading(path, url.searchParams);
      return answers === undefined ? refuse(501, `Method '${method} ${path}' not implemented`) : give(answers);
    });
  });
  await new Promise<void>(resolve => server.listen(port, "127.0.0.1", resolve));
  return {
    port: (server.address() as AddressInfo).port, fingerprint: new X509Certificate(identity.cert).fingerprint256, seen, tokens,
    close: () => new Promise(resolve => (server.close(() => resolve()), server.closeAllConnections())),
  };
}

function ticket(form: URLSearchParams, give: (data: unknown) => unknown, refuse: (status: number, message: string) => unknown): unknown {
  const username = form.get("username") ?? "", session = { username: "root@pam", ticket: "PVE:root@pam:in", CSRFPreventionToken: "csrf" };
  if (form.has("tfa-challenge")) return form.get("password") === `totp:${code}` ? give(session) : refuse(401, "authentication failure");
  if (form.get("password") !== password) return refuse(401, "authentication failure");
  return username === "root@pam" ? give(session) : give({ username, ticket: "PVE:!tfa!half", NeedTFA: 1 });
}

const now = () => Math.floor(Date.now() / 1000);
const card = (mac: string, address: string) => [{ "hardware-address": mac, "ip-addresses": [{ "ip-address": address }] }];
const addresses: Record<string, [string, string]> = {
  "100": ["bc:24:11:00:00:64", "192.168.1.74"], "108": ["bc:24:11:3b:52:c1", "192.168.1.82"], "109": ["bc:24:11:00:00:6d", "192.168.1.90"], "110": ["bc:24:11:4a:7e:bb", "192.168.1.46"],
};

function reading(path: string, asked: URLSearchParams): unknown {
  const machine = path.match(/^\/nodes\/aris\/(?:lxc|qemu)\/(\d+)\/(.+)$/), [mac, address] = addresses[machine?.[1] ?? ""] ?? ["", ""];
  if (machine?.[2] === "config") return { net0: `bridge=vmbr0,hwaddr=${mac.toUpperCase()}` };
  if (machine?.[2] === "interfaces") return card(mac, address);
  if (machine?.[2] === "agent/network-get-interfaces") return { result: card(mac, address) };
  switch (path) {
    case "/nodes": return [{ node: "aris" }];
    case "/cluster/resources": return recorded("resources");
    case "/nodes/aris/status": return recorded("host");
    case "/cluster/backup-info/not-backed-up": return [100, 108, 109, 110].map(vmid => ({ vmid }));
    case "/cluster/tasks": return [{ upid: "UPID:aris:1", type: "vzstart", id: "109", starttime: now() - 31_000, endtime: now() - 30_990, status: "OK" }];
    case "/nodes/aris/rrddata": return invented(asked.get("timeframe") ?? "hour");
    default: return undefined;
  }
}

/** Not measured anywhere: it only has the look of a quiet host. */
function invented(timeframe: string): unknown[] {
  const step = { hour: 60, day: 1800, week: 10_800, month: 43_200 }[timeframe] ?? 604_800, end = Math.floor(now() / step) * step;
  return Array.from({ length: 70 }, (_, index) => {
    const wave = Math.sin(index / 4) * 0.0012 + Math.sin(index / 1.7) * 0.0008, burst = index === 58 ? 0.017 : index === 41 ? 0.005 : 0;
    return { time: end - (69 - index) * step, cpu: 0.0182 + wave + burst, memused: 9.2e9 + Math.sin(index / 9) * 1.5e8, memtotal: 16_537_030_656, netin: 7400 + wave * 9e5 + burst * 2e5, netout: 3300 + wave * 5e5 };
  });
}
