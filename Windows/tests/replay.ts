import { execFileSync } from "node:child_process";
import { createHash, X509Certificate } from "node:crypto";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { createServer } from "node:https";
import type { AddressInfo } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { Bare, Beside } from "./beside.ts";
import type { Consoles } from "./consoles.ts";
import { Scene } from "./scene.ts";
import { Refused } from "./walls.ts";

/** A Proxmox played on this computer, behind a certificate it has signed itself: real answers, and nobody's password. */
export type Replay = { port: number; fingerprint: string; seen: { method: string; path: string; query: string; body: string }[]; tokens: Map<string, string>; consoles: Consoles; scene: Scene; close: () => Promise<void> };

export const password = "pas-un-vrai-mot-de-passe", code = "123456";

export async function replay(port = 0): Promise<Replay> {
  const folder = mkdtempSync(join(tmpdir(), "trame-"));
  const [key, cert] = [join(folder, "key.pem"), join(folder, "cert.pem")];
  execFileSync("openssl", ["req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1", "-nodes", "-keyout", key, "-out", cert, "-days", "2", "-subj", "/CN=aris.lan"], { stdio: "ignore" });
  const identity = { key: readFileSync(key), cert: readFileSync(cert) };
  rmSync(folder, { recursive: true });

  const seen: Replay["seen"] = [], tokens = new Map<string, string>(), scene = new Scene();
  const server = createServer(identity, (request, answer) => {
    const pieces: Buffer[] = [];
    request.on("data", (piece: Buffer) => pieces.push(piece));
    request.on("end", () => {
      const url = new URL(request.url ?? "/", "https://replay"), body = Buffer.concat(pieces).toString(), path = decodeURIComponent(url.pathname.replace("/api2/extjs", "")), method = request.method ?? "";
      seen.push({ method, path, query: url.search.slice(1), body });
      const give = (data: unknown) => answer.writeHead(200, { "Content-Type": "application/json" }).end(JSON.stringify(data instanceof Bare ? { data: data.data } : data instanceof Beside ? { success: 1, data: data.data, ...data.beside } : { success: 1, data }));
      const refuse = (status: number, message: string) => answer.writeHead(200).end(JSON.stringify({ success: 0, status, message, data: null }));
      if (path === "/access/domains" && method === "GET") return give(scene.people.realms.map(({ realm, type, comment }) => ({ realm, type, comment })));
      if (path === "/access/ticket") return ticket(new URLSearchParams(body), give, refuse);

      const session = request.headers.cookie?.match(/PVEAuthCookie=([^;]+)/)?.[1], token = request.headers.authorization?.match(/^PVEAPIToken=([^=]+)=(.+)$/);
      const isIn = session !== undefined ? decodeURIComponent(session) === "PVE:root@pam:in" && (method === "GET" || request.headers.csrfpreventiontoken === "csrf") : token && tokens.get(token[1] ?? "") === token[2];
      if (!isIn) return answer.writeHead(401, "No ticket").end();

      const own = path.match(/^\/access\/users\/([^/]+)\/token(?:\/(.+))?$/);
      // Never with a token.
      if (path.startsWith("/access/tfa") && method !== "GET" && token) return refuse(403, "Permission check failed (not available with API token, need proper ticket)");
      // Those of the app itself: they open the door. The others are only for show.
      if (own && (!own[2] || own[2].startsWith("trame"))) {
        const id = `${own[1]}!${own[2]}`;
        if (method === "GET") return give([...tokens.keys()].map(known => ({ tokenid: known.split("!")[1] })));
        if (method === "DELETE") {
          tokens.delete(id);
          return give(null);
        }
        tokens.set(id, crypto.randomUUID());
        return give({ "full-tokenid": id, value: tokens.get(id) });
      }
      try {
        const sent = path.endsWith("/upload") && readForm(Buffer.concat(pieces), request.headers["content-type"] ?? "");
        const answers = scene.answer(method, path, sent || (method === "GET" ? url.searchParams : new URLSearchParams(body || url.search)));
        return answers === undefined ? refuse(501, `Method '${method} ${path}' not implemented`) : give(answers);
      } catch (error) {
        if (error instanceof Refused) return refuse(500, error.message);
        throw error;
      }
    });
  });
  server.on("upgrade", (request, line, head) => scene.consoles.welcome(request, line, head));
  await new Promise<void>(resolve => server.listen(port, "127.0.0.1", resolve));
  return {
    port: (server.address() as AddressInfo).port, fingerprint: new X509Certificate(identity.cert).fingerprint256, seen, tokens, consoles: scene.consoles, scene,
    close: () => new Promise(resolve => (scene.consoles.close(), server.close(() => resolve()), server.closeAllConnections())),
  };
}

/** A form with one file in it, as Proxmox reads it: what comes after the file is not seen. The file itself becomes its `name`, `size` and `sha256`. */
function readForm(form: Buffer, type: string): URLSearchParams {
  const edge = `--${type.match(/boundary=(.+)/)?.[1]}`, found = new URLSearchParams();
  for (let at = form.indexOf(edge); at >= 0; ) {
    const head = form.indexOf("\r\n\r\n", at), next = form.indexOf(`\r\n${edge}`, head), words = form.subarray(at, head).toString(), name = words.match(/ name="([^"]+)"/)?.[1], file = words.match(/ filename="([^"]+)"/)?.[1];
    if (head < 0 || next < 0 || !name) break;
    const content = form.subarray(head + 4, next);
    if (file) return new URLSearchParams([...found, ["filename", file], ["size", String(content.length)], ["sha256", createHash("sha256").update(content).digest("hex")]]);
    found.set(name, content.toString());
    at = next + 2;
  }
  return found;
}

function ticket(form: URLSearchParams, give: (data: unknown) => unknown, refuse: (status: number, message: string) => unknown): unknown {
  const username = form.get("username") ?? "", session = { username: "root@pam", ticket: "PVE:root@pam:in", CSRFPreventionToken: "csrf" };
  if (form.has("tfa-challenge")) return form.get("password") === `totp:${code}` ? give(session) : refuse(401, "authentication failure");
  if (form.get("password") !== password) return refuse(401, "authentication failure");
  return username === "root@pam" ? give(session) : give({ username, ticket: "PVE:!tfa!half", NeedTFA: 1 });
}
