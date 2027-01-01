import { Check, ScrollText, X } from "lucide-react";
import { useEffect, useState } from "react";
import { Button } from "../design/buttons.tsx";
import { precise } from "../design/format.ts";
import { Block, Empty, Explanation, ListRow } from "../design/parts.tsx";
import { failureOf, type Reading, reading, valueOf } from "../machines/file.ts";
import { type Firewall, type LogEntry, newRule, readingLog, type Rule, wall } from "../proxmox/firewall.ts";
import type { Link } from "../servers/link.ts";
import type { Known } from "../servers/session.ts";
import { rangeIn, writeRange } from "./address.ts";
import type { FirewallDesk } from "./desk.ts";
import { deciderOf, type Draft, draftOf, inWords, type RuleContext, unfolded, verdictIn, verdicts } from "./rules.ts";
import { serviceNamed, serviceOn, spokenService } from "./services.ts";

/** The same thing that came several times: whoever tries a door tries it a hundred times. */
type Line = { last: LogEntry; count: number };
const gathered = (entries: LogEntry[]): Line[] =>
  [...Map.groupBy(entries, ({ chain, action, isByPolicy, source, transport, port }) => [chain, action, isByPolicy, source, transport, port].join(" ")).values()].map(group => ({ last: group.at(-1)!, count: group.length })).sort((a, b) => b.last.at - a.last.at || b.last.line - a.last.line);

const comesIn = ({ chain }: LogEntry) => !chain.endsWith("-OUT");
/** The journal writes out all the zeros of an IPv6 address. */
const plain = (address: string) => { const range = rangeIn(address); return range ? writeRange(range) : address; };
const serviceOf = ({ transport, port }: LogEntry) => (transport === "icmp" ? serviceNamed("Ping") : serviceOn(transport, port));
/** « SSH depuis home-lab ». @param names those of addresses people know */
function sentence(entry: LogEntry, names: Map<string, string>): string {
  const service = serviceOf(entry), subject = service ? spokenService(service) : [entry.transport.toUpperCase(), entry.port].filter(Boolean).join(" "), address = plain(comesIn(entry) ? entry.source : entry.destination);
  return `${subject.charAt(0).toUpperCase()}${subject.slice(1)} ${comesIn(entry) ? "depuis" : "vers"} ${names.get(address) ?? address}`;
}
/** Which rule decided, or why none had to. */
function reasonFor(entry: LogEntry, rules: Rule[], { groups = [], book }: RuleContext): string | undefined {
  if (entry.isByPolicy) return "Aucune règle n’en parle";
  const known = { "PVEFW-blacklist": "Dans blacklist", "PVEFW-smurflog": "Fausse diffusion", "PVEFW-logflags": "Paquet impossible" }[entry.chain];
  if (known) return known;
  // `veth109i1-IN` is the second card of 109.
  const [, card] = entry.chain.match(/^(?:tap|veth)\d+i(\d+)-(?:IN|OUT)$/) ?? [];
  const rule = deciderOf(unfolded(rules, comesIn(entry) ? "in" : "out", groups), { source: rangeIn(entry.source), destination: rangeIn(entry.destination), transport: entry.transport, port: entry.port, card: card && `net${card}` }, book);
  return rule?.action === entry.action ? `Règle «\u00A0${inWords(rule)}\u00A0»` : undefined;
}
/** What would let it through the next time. */
function remedyFor(entry: LogEntry): Rule {
  const service = serviceOf(entry);
  return newRule({ direction: comesIn(entry) ? "in" : "out", ...(service ? { macro: service.name } : { proto: entry.transport, dport: entry.port === undefined ? undefined : String(entry.port) }), ...(comesIn(entry) ? { source: plain(entry.source) } : { dest: plain(entry.destination) }) });
}

/** Whose addresses those are: `192.168.1.120` is `home-lab`. */
export const namesByAddress = ({ cluster, addresses }: Known): Map<string, string> => new Map((cluster?.machines ?? []).flatMap(({ id, name }) => (addresses[id] ?? []).map(address => [address, name] as const)));

const few = 6;

/** Who was turned away, from what, when and why. A line gives the rule that would let it in. @param desk of the machine or of the host: whether anything is written down is set there @param rules in the order they are tried */
export function JournalBlock({ desk, firewall, link, rules, context, names, write }: { desk: FirewallDesk; firewall: Firewall; link: Link; rules: Rule[]; context: RuleContext; names: Map<string, string>; write: (draft: Draft) => void }) {
  const [log, setLog] = useState<Reading<LogEntry[]>>(), [showsAll, setShowsAll] = useState(false), lines = gathered(valueOf(log) ?? []), failure = failureOf(log);
  useEffect(() => {
    let isOver = false, timer: ReturnType<typeof setTimeout>, end: number | undefined, entries: LogEntry[] = [];
    const follow = async () => {
      const answer = await reading(() => readingLog(link, desk.place, end)), news = valueOf(answer);
      if (isOver) return;
      if (news) {
        entries = [...entries, ...news.entries].slice(-1000);
        if (end === undefined || news.entries.length) setLog({ value: entries });
        end = news.end;
      } else if (end === undefined) setLog(answer as Reading<LogEntry[]>);
      timer = setTimeout(follow, 3_000);
    };
    void follow();
    return () => { isOver = true; clearTimeout(timer); };
  }, [link, desk]);
  return (
    <Block title="Journal" count={lines.length || undefined}>
      {failure && <Explanation>{failure}</Explanation>}
      {valueOf(log) && !lines.length && (firewall.options.get(wall.incomingLog) === "nolog" ? <Empty icon={ScrollText} text="Ce qui est refusé n’est pas noté"><Button onClick={() => desk.set(wall.incomingLog, "info")}>Le noter</Button></Empty> : <Empty icon={ScrollText} text="Rien n’a été refusé" />)}
      <div>
        {(showsAll ? lines : lines.slice(0, few)).map(({ last, count }) => {
          const verdict = verdictIn(last.action) ?? "DROP", isRefused = verdict !== "ACCEPT";
          return (
            <ListRow key={last.line} icon={isRefused ? X : Check} tint={verdicts[verdict].tint} title={sentence(last, names)} detail={[verdicts[verdict].outcome, precise(last.at), count > 1 && `${count} fois`, reasonFor(last, rules, context)].filter(Boolean).join("\u2003")}>
              {isRefused && <Button onClick={() => write(draftOf(remedyFor(last), true))}>{comesIn(last) ? "Laisser entrer…" : "Laisser sortir…"}</Button>}
            </ListRow>
          );
        })}
        {lines.length > few && <Button weight="quiet" style={{ marginLeft: -12 }} onClick={() => setShowsAll(!showsAll)}>{showsAll ? "Montrer moins" : "Tout montrer"}</Button>}
      </div>
    </Block>
  );
}
