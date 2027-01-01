import { Fields } from "./configuration/fields.ts";
import type { Options } from "./options.ts";

/** A request to a web address. Its address, the values of its headers and its body are templates: see `filled`. @property address `https://ntfy.example.com/{{ secrets.topic }}` @property secrets the names of what it keeps secret. What is behind them is never told */
export type Webhook = { method: "post" | "put" | "get"; address: string; headers: { name: string; value: string }[]; body: string; secrets: string[] };
export const methods = ["post", "put", "get"] as const;
export const newWebhook = (webhook: Partial<Webhook> = {}): Webhook => ({ method: "post", address: "", headers: [], body: "", secrets: [], ...webhook });

const written = (text: string) => btoa(String.fromCharCode(...new TextEncoder().encode(text))), read = (text: string) => new TextDecoder("utf-8", { fatal: true }).decode(Uint8Array.from(atob(text), letter => letter.charCodeAt(0)));
export const readWebhook = ({ url = [], method = [], body = [], header = [], secret = [] }: Options): Webhook => ({
  address: url[0] ?? "", method: methods.find(known => known === method[0]) ?? "post", body: read(body[0] ?? ""), headers: header.map(text => { const fields = Fields.read(text); return { name: fields.get("name") ?? "", value: read(fields.get("value") ?? "") }; }),
  secrets: secret.flatMap(text => Fields.read(text).get("name") ?? []),
});
/** @param typed the secrets that were typed, by name. A name alone keeps what the server has. One that is left out is forgotten */
export const webhookOptions = ({ method, address, headers, body, secrets }: Webhook, typed: Record<string, string>): Record<string, string | string[]> => ({
  url: address, method, body: written(body), header: headers.map(({ name, value }) => `name=${name},value=${written(value)}`), secret: secrets.map(name => (typed[name] ? `name=${name},value=${written(typed[name])}` : `name=${name}`)),
});

/** A webhook for a service people have on their phone, written for them. @property server `https://ntfy.sh` or one of one's own, with a token when it guards its topics @property hasDetails all that Proxmox has to say, and not the title alone */
export type Recipe = { hasDetails: boolean } & ({ service: "ntfy"; server: string; hasToken: boolean } | { service: "discord" | "slack" | "telegram" });
const topic = "/{{ secrets.topic }}", title = "{{ escape title }}", json = (address: string, body: string, secrets = ["token"]) => newWebhook({ address, headers: [{ name: "Content-Type", value: "application/json" }], body, secrets });
/** With the message in a file: Discord and Telegram refuse one that is longer than a few thousand letters, and the log of a backup is. */
function form(address: string, fields: Record<string, string>, file: string, secrets = ["token"]): Webhook {
  const edge = "trame-4f1c9a7e", parts = [...Object.keys(fields).sort().map(name => `Content-Disposition: form-data; name="${name}"\r\n\r\n${fields[name]}`), `Content-Disposition: form-data; name="${file}"; filename="proxmox.txt"\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n{{ message }}\r\n`];
  return newWebhook({ address, headers: [{ name: "Content-Type", value: `multipart/form-data; boundary=${edge}` }], body: `${parts.map(part => `--${edge}\r\n${part}\r\n`).join("")}--${edge}--\r\n`, secrets });
}
export function webhookFrom(recipe: Recipe): Webhook {
  const { hasDetails } = recipe;
  switch (recipe.service) {
    case "ntfy":
      // Apart from the message: ntfy makes a file of one that is long, and only the title is read then. Proxmox sends no accent in a header, and only the mails of the system have some.
      return newWebhook({
        address: recipe.server + topic, body: hasDetails ? "{{ message }}" : "{{ title }}", secrets: recipe.hasToken ? ["token", "topic"] : ["topic"],
        headers: [...(hasDetails ? [{ name: "Title", value: "{{ title }}" }] : []), { name: "Priority", value: '{{#if (eq severity "error")}}high{{else}}default{{/if}}' }, ...(recipe.hasToken ? [{ name: "Authorization", value: "Bearer {{ secrets.token }}" }] : [])],
      });
    case "discord": { const address = "https://discord.com/api/webhooks/{{ secrets.token }}", body = `{"content": "${title}"}`; return hasDetails ? form(address, { payload_json: body }, "files[0]") : json(address, body); }
    case "slack": return json("https://hooks.slack.com/services/{{ secrets.token }}", hasDetails ? `{"text": "*${title}*\\n\`\`\`{{ escape message }}\`\`\`"}` : `{"text": "${title}"}`);
    case "telegram": {
      const address = "https://api.telegram.org/bot{{ secrets.token }}/", secrets = ["chat", "token"];
      return hasDetails ? form(`${address}sendDocument`, { caption: "{{ title }}", chat_id: "{{ secrets.chat }}" }, "document", secrets) : json(`${address}sendMessage`, `{"chat_id": "{{ secrets.chat }}", "text": "${title}"}`, secrets);
    }
  }
}
/** The one that writes this very webhook. Nothing when somebody wrote it by hand. */
export function recipeOf(webhook: Webhook): Recipe | undefined {
  // In whatever order the server keeps them.
  const server = webhook.address.split(topic)[0]!, spelled = (one: Webhook) => JSON.stringify([one.method, one.address, one.headers.map(({ name, value }) => [name, value]), one.body, one.secrets.toSorted()]);
  const all = [true, false].flatMap((hasDetails): Recipe[] => [{ service: "ntfy", server, hasToken: false, hasDetails }, { service: "ntfy", server, hasToken: true, hasDetails }, { service: "discord", hasDetails }, { service: "slack", hasDetails }, { service: "telegram", hasDetails }]);
  return all.find(recipe => spelled(webhookFrom(recipe)) === spelled(webhook));
}
/** What a service gives is a whole address, and the end of it is the secret. Nothing when it is not one of its addresses. */
export function secretIn(service: Recipe["service"], pasted: string): string | undefined {
  const own = { discord: /^https:\/\/(?:[a-z]+\.)?discord(?:app)?\.com\/api\/(?:v\d+\/)?webhooks\/(\d+\/[\w-]+)$/, slack: /^https:\/\/hooks\.slack\.com\/services\/([a-z0-9]+\/[a-z0-9]+\/[a-z0-9]+)$/i, ntfy: undefined, telegram: undefined }[service];
  return own && pasted.trim().match(own)?.[1];
}

/** A notification as Proxmox writes it, to see what a webhook would make of it. @property timestamp in seconds @property fields `type`, `hostname`, `job-id` */
export type Example = { title: string; message: string; severity: string; timestamp: number; fields: Record<string, string> };
/** A backup that did not work, with the beginning of what Proxmox tells of it. */
export const failedBackup = (machine: string, host: string): Example => ({
  title: `vzdump backup status (${host}): backup failed`, severity: "error", timestamp: Math.floor(Date.now() / 1000), fields: { type: "vzdump", hostname: host },
  message: `Details\n=======\nVMID Name Status Time Size Filename\n109  ${machine}  err    2s   0 B  null\n\nTotal running time: 2s\nTotal size: 0 B\n\nLogs\n====\n109: ERROR: Backup of VM 109 failed - No space left on device\n`,
});

/** What would keep a template from leaving, or from saying something. `unclosed`: `{{ title`, or an `if` without its end. `unknownValue`: Proxmox would write nothing there. `unknownHelper`: Proxmox would send nothing at all. `elaborate`: Handlebars can do more than this knows, and Proxmox may well understand. */
export class TemplateFlaw extends Error {
  readonly is: "unclosed" | "unknownValue" | "unknownHelper" | "elaborate";
  readonly about: string;
  constructor(is: TemplateFlaw["is"], about: string) {
    super(`${is}: ${about}`);
    [this.is, this.about] = [is, about];
  }
}
type Json = null | boolean | number | string | Json[] | { [name: string]: Json };
type Expression = { is: "literal"; value: Json } | { is: "path"; path: string } | { is: "call"; name: string; given: Expression[] };
type Piece = { is: "text"; text: string } | { is: "value"; expression: Expression } | { is: "choice"; condition: Expression; then: Piece[]; otherwise: Piece[] };

/**
 * A text with places to fill in, `Alerte : {{ title }}`, that Proxmox writes with Handlebars.
 * This knows what a webhook needs of it: the values, `escape`, `json`, `url-encode`, and `if` with its comparisons. It shows what would leave, and finds what would not.
 */
export function fillTemplate(text: string, values: Json): string {
  let rest = text;
  /** @param block the `if` it is in, that `{{else}}` or `{{/if}}` ends */
  const piecesUntil = (block?: string): { pieces: Piece[]; end: string } => {
    const pieces: Piece[] = [];
    for (let at = rest.indexOf("{{"); at >= 0; at = rest.indexOf("{{")) {
      const before = rest.slice(0, at);
      rest = rest.slice(at + 2);
      if (before.endsWith("\\")) { pieces.push({ is: "text", text: `${before.slice(0, -1)}{{` }); continue; }
      pieces.push({ is: "text", text: before });
      const end = rest.startsWith("!--") ? "--}}" : rest.startsWith("{") ? "}}}" : "}}", closing = rest.indexOf(end);
      if (closing < 0) throw new TemplateFlaw("unclosed", `{{${rest.slice(0, 24)}`);
      const tag = rest.slice(0, closing).replace(/^[{&\s]+|[{&\s]+$/g, "");
      rest = rest.slice(closing + end.length);
      if (tag.startsWith("!")) continue;
      if (block && (tag === "else" || tag === `/${block}`)) return { pieces, end: tag };
      if (tag === "else" || tag.startsWith("/")) throw new TemplateFlaw("unclosed", `{{${tag}}}`);
      if (!/^[#>~^*]|~$/.test(tag)) { pieces.push({ is: "value", expression: readExpression(tag) }); continue; }
      const name = ["if", "unless"].find(name => tag.startsWith(`#${name} `));
      if (!name) throw new TemplateFlaw("elaborate", tag);
      const condition = readExpression(tag.slice(name.length + 2)), first = piecesUntil(name), second = first.end === "else" ? piecesUntil(name).pieces : [];
      pieces.push({ is: "choice", condition, ...(name === "if" ? { then: first.pieces, otherwise: second } : { then: second, otherwise: first.pieces }) });
    }
    if (block) throw new TemplateFlaw("unclosed", `{{#${block}`);
    return { pieces: [...pieces, { is: "text", text: rest }], end: "" };
  };
  const write = (pieces: Piece[]): string => pieces.map(piece => (piece.is === "text" ? piece.text : piece.is === "value" ? plain(evaluate(piece.expression, values)) : write(isTruthy(evaluate(piece.condition, values)) ? piece.then : piece.otherwise))).join("");
  return write(piecesUntil().pieces);
}
/** `title`, `escape title`, `(eq severity "error")` */
function readExpression(text: string): Expression {
  const words = text.match(/[()]|"[^"]*"|'[^']*'|[^\s()"']+/g) ?? [], unclosed = () => new TemplateFlaw("unclosed", text);
  const one = (): Expression => {
    const word = words.shift();
    if (word === undefined) throw unclosed();
    if (word === "(") { const inner = call(); if (words.shift() !== ")") throw unclosed(); return inner; }
    if (/^["']/.test(word)) return { is: "literal", value: word.slice(1, -1) };
    return /^-?\d+$/.test(word) ? { is: "literal", value: Number(word) } : word === "true" || word === "false" ? { is: "literal", value: word === "true" } : { is: "path", path: word };
  };
  const call = (): Expression => {
    const first = one(), given: Expression[] = [];
    if (first.is !== "path") return first;
    while (words[0] !== undefined && words[0] !== ")") given.push(one());
    return given.length ? { is: "call", name: first.path, given } : first;
  };
  const expression = call();
  if (words.length) throw unclosed();
  return expression;
}
// How Handlebars writes a value, and what it takes for true.
const plain = (value: Json): string => (value === null ? "" : typeof value === "object" ? JSON.stringify(value) : String(value)), isTruthy = (value: Json): boolean => (Array.isArray(value) ? value.length > 0 : value !== null && typeof value === "object" ? Object.keys(value).length > 0 : !!value);
/** What Proxmox escapes, and nothing more. */
const inAddress = (text: string) => encodeURIComponent(text).replace(/[!'()*]/g, letter => `%${letter.charCodeAt(0).toString(16).toUpperCase()}`);
function evaluate(expression: Expression, values: Json): Json {
  if (expression.is === "literal") return expression.value;
  if (expression.is === "path") {
    let value = values;
    for (const [index, key] of expression.path.split(".").entries()) {
      if (value === null || typeof value !== "object" || Array.isArray(value) || !Object.hasOwn(value, key)) {
        // The fields differ from one notification to the next.
        if (index === 1 && expression.path.startsWith("fields.")) return null;
        throw new TemplateFlaw("unknownValue", expression.path);
      }
      value = value[key]!;
    }
    return value;
  }
  const { name, given } = expression, all = given.map(one => evaluate(one, values)), [first = null, second = null] = all, cannot = () => new TemplateFlaw("unknownValue", given.flatMap(one => (one.is === "path" ? [one.path] : [])).join(" "));
  switch (name) {
    case "escape": case "url-encode": if (typeof first !== "string") throw cannot(); return name === "escape" ? JSON.stringify(first).slice(1, -1) : inAddress(first);
    case "json": return JSON.stringify(first);
    case "not": return !isTruthy(first);
    case "eq": case "ne": case "and": case "or":
      if (all.length !== 2) throw cannot();
      return name === "eq" || name === "ne" ? (JSON.stringify(first) === JSON.stringify(second)) === (name === "eq") : name === "and" ? isTruthy(first) && isTruthy(second) : isTruthy(first) || isTruthy(second);
    case "gt": case "gte": case "lt": case "lte": case "len": case "lookup": case "log": throw new TemplateFlaw("elaborate", name);
    default: throw new TemplateFlaw("unknownHelper", name);
  }
}
/** What would leave for a notification, its secrets hidden. Throws a `TemplateFlaw`. */
export function filled(webhook: Webhook, example: Example): Webhook {
  const values: Json = { ...example, secrets: Object.fromEntries(webhook.secrets.map(name => [name, "••••••"])) };
  return { ...webhook, address: fillTemplate(webhook.address, values), headers: webhook.headers.map(({ name, value }) => ({ name, value: fillTemplate(value, values) })), body: fillTemplate(webhook.body, values) };
}
