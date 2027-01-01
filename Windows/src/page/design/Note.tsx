import { Fragment, type ReactNode } from "react";
import styles from "../machines/machine.module.css";

// Notes are Markdown, and the scripts people install containers with leave some made of HTML. Nothing of it is given to the browser as it is.

const tag = /<\/?(a|abbr|b|big|blockquote|br|center|code|div|em|font|h[1-6]|hr|i|img|li|ol|p|pre|s|small|span|strike|strong|sub|sup|table|tbody|td|tfoot|th|thead|tr|u|ul)\b[^>]*>/gi;

/** Turns the HTML that means something into Markdown, and drops the rest with its pictures. `<adresse>` in a note stays there. */
export function markdownIn(source: string): string {
  if (source.search(tag) < 0) return source;
  const text = source
    .replace(/<!--.*?-->|<(script|style|svg)\b.*?<\/\1>|<img\b[^>]*>/gis, "")
    .replace(/<a\b[^>]*?href\s*=\s*["']([^"']*)["'][^>]*>(.*?)<\/a>/gis, (_, address: string, inside: string) => {
      const title = inside.replace(tag, "").trim();
      // Nothing is left of a picture that led somewhere.
      return title && `[${title}](${address})`;
    })
    .replace(/<h([1-6])\b[^>]*>/gi, (_, level: string) => `\n\n${"#".repeat(Number(level))} `)
    .replace(/<li\b[^>]*>/gi, "\n- ").replace(/<br\b[^>]*>/gi, "\n").replace(/<\/?(b|strong)\b[^>]*>/gi, "**").replace(/<\/?code\b[^>]*>/gi, "`")
    .replace(/<\/?(p|div|h[1-6]|ul|ol|table|tr|center|blockquote)\b[^>]*>/gi, "\n\n").replace(tag, "");
  // Indented the way HTML is, it would read as code.
  return text.split("\n").map(line => line.trim()).join("\n").replace(/\n{3,}/g, "\n\n").trim();
}

const inline = /(`[^`]+`)|(\*\*[^*]+\*\*|__[^_]+__)|(\*[^*\s][^*]*\*|_[^_\s][^_]*_)|\[([^\]]+)\]\(<?([^)>\s]+)>?\)|(https?:\/\/[^\s<>)]+[^\s<>).,;:!?]|(?:[a-z0-9-]+\.)+(?:com|fr|org|net|io|dev|app|lan|local|be|ch|eu)(?:\/[^\s<>)]*)?)(?![\w@])/gi;

/** What is inside a line. */
function spans(text: string): ReactNode[] {
  const parts: ReactNode[] = [];
  let end = 0;
  for (const match of text.matchAll(inline)) {
    const [whole, code, strong, stressed, title, address, bare] = match;
    // An address of mail is not that of a page.
    if (bare && text[match.index - 1] === "@") continue;
    parts.push(text.slice(end, match.index));
    end = match.index + whole.length;
    if (code) parts.push(<code>{code.slice(1, -1)}</code>);
    else if (strong) parts.push(<strong>{strong.slice(2, -2)}</strong>);
    else if (stressed) parts.push(<em>{stressed.slice(1, -1)}</em>);
    else parts.push(<Away to={address ?? (/^https?:/i.test(bare!) ? bare! : `https://${bare}`)}>{title ?? bare!}</Away>);
  }
  return [...parts, text.slice(end)].map((part, index) => <Fragment key={index}>{part}</Fragment>);
}

const Away = ({ to, children }: { to: string; children: string }) => (
  <a href={to} title={to} onClick={event => { event.preventDefault(); void window.trame.openLink(to).catch(() => undefined); }}>{children}</a>
);

/** Lines stay as they were typed. */
const lines = (text: string): ReactNode => text.split("\n").map((line, index) => <Fragment key={index}>{index > 0 && <br />}{spans(line)}</Fragment>);

/** A note, laid out to be read. */
export function Note({ source }: { source: string }) {
  const blocks: ReactNode[] = [], rest = markdownIn(source).split(/\r?\n/);
  while (rest.length) {
    const line = rest.shift()!;
    if (!line.trim() || /^\s*([-*_]\s*){3,}$/.test(line)) continue;
    const take = (belongs: (line: string) => boolean): string[] => {
      const taken = [line];
      while (rest[0] !== undefined && belongs(rest[0])) taken.push(rest.shift()!);
      return taken;
    };
    const heading = line.match(/^(#{1,6})\s+(.*)$/);
    if (/^```/.test(line)) {
      const end = rest.findIndex(line => /^```/.test(line)), code = rest.splice(0, end < 0 ? rest.length : end + 1);
      blocks.push(<pre><code>{code.slice(0, end < 0 ? undefined : -1).join("\n")}</code></pre>);
    } else if (heading) {
      const Title = `h${heading[1]!.length}` as "h1";
      blocks.push(<Title>{spans(heading[2]!)}</Title>);
    } else if (/^\s*([-*+•]|\d+[.)])\s+/.test(line)) {
      const items = take(line => /^\s*([-*+•]|\d+[.)])\s+/.test(line)), List = /^\s*\d/.test(line) ? "ol" : "ul";
      blocks.push(<List>{items.map((item, index) => <li key={index} style={{ marginLeft: Math.min(3, Math.floor(item.search(/\S/) / 2)) * 16 }}>{spans(item.replace(/^\s*([-*+•]|\d+[.)])\s+/, ""))}</li>)}</List>);
    } else if (/^>/.test(line)) blocks.push(<blockquote>{lines(take(line => /^>/.test(line)).map(line => line.replace(/^>\s?/, "")).join("\n"))}</blockquote>);
    else if (/^\s*\|.*\|\s*$/.test(line)) {
      const rows = take(line => /^\s*\|.*\|\s*$/.test(line)).map(row => row.trim().slice(1, -1).split("|").map(cell => cell.trim())), hasHeads = rows[1]?.every(cell => /^:?-+:?$/.test(cell));
      blocks.push(<table><tbody>{rows.filter((_, index) => !(hasHeads && index === 1)).map((row, index) => <tr key={index}>{row.map((cell, column) => (hasHeads && index === 0 ? <th key={column}>{spans(cell)}</th> : <td key={column}>{spans(cell)}</td>))}</tr>)}</tbody></table>);
    } else blocks.push(<p>{lines(take(line => !!line.trim() && !/^(#{1,6}\s|```|>|\s*([-*+•]|\d+[.)])\s+|\s*\|.*\|\s*$)/.test(line)).join("\n"))}</p>);
  }
  return <div className={styles.note}>{blocks.map((block, index) => <Fragment key={index}>{block}</Fragment>)}</div>;
}
