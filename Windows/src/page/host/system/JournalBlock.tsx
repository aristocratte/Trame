import { Check, Copy, TextAlignStart } from "lucide-react";
import { Fragment, useEffect, useLayoutEffect, useRef, useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { IconButton, Picker, TextField } from "../../design/controls.tsx";
import { Block, Empty, Explanation } from "../../design/parts.tsx";
import { type Reading, reading, valueOf } from "../../machines/file.ts";
import { readingClock } from "../../proxmox/hostClock.ts";
import { hostTime, isRestart, type JournalLine, type JournalQuery, type Mark, readingJournal } from "../../proxmox/journal.ts";
import type { Service } from "../../proxmox/services.ts";
import { attempt, type Link } from "../../servers/link.ts";
import { useHost } from "../host.ts";
import styles from "./system.module.css";
import { journalDay, ownZone, plainLine, serviceWords, toneOf } from "./words.ts";

const periods = [{ value: "live", title: "En direct" }, { value: "hour", title: "Dernière heure" }, { value: "day", title: "24 heures" }, { value: "week", title: "7 jours" }, { value: "date", title: "Un jour" }] as const;
type Period = (typeof periods)[number]["value"];
const hour = 3_600, today = () => new Date().toLocaleDateString("sv-SE");

/** When a day starts where the host is: its midnight is not ours. @param date `2027-01-01` */
export function midnightOf(date: string, zone: string): number {
  const asHere = Date.parse(`${date}T00:00:00Z`) / 1000, shown = Date.parse(`${hostTime(asHere, zone).replace(" ", "T")}Z`) / 1000;
  return asHere - (shown - asHere);
}
function queryFor(service: string | undefined, period: Period, date: string, zone: string): JournalQuery {
  const now = Date.now() / 1000, next = new Date(`${date}T12:00:00Z`);
  next.setUTCDate(next.getUTCDate() + 1);
  switch (period) {
    // One service may have been silent for hours.
    case "live": return { service, zone, since: service ? now - 24 * hour : undefined };
    case "hour": return { service, zone, since: now - hour };
    case "day": return { service, zone, since: now - 24 * hour };
    case "week": return { service, zone, since: now - 168 * hour };
    case "date": return { service, zone, since: midnightOf(date, zone), until: midnightOf(next.toISOString().slice(0, 10), zone) };
  }
}

/** The journal of a host, as it is written. It goes on for as long as it is on show when it is live. */
function useJournal(link: Link, node: string, service: string | undefined, period: Period, date: string): Reading<JournalLine[]> {
  const [lines, setLines] = useState<Reading<JournalLine[]>>();
  useEffect(() => {
    let isOver = false, timer: ReturnType<typeof setTimeout> | undefined, mark: Mark | undefined, all: JournalLine[] | undefined;
    setLines(undefined);
    const go = async (query: JournalQuery) => {
      const page = await reading(() => readingJournal(link, node, query, mark));
      if (isOver) return;
      // One that does not answer for a moment has written nothing less.
      if (page && "value" in page) {
        if (page.value.lines.length || !all) setLines({ value: (all = [...(all ?? []), ...page.value.lines]) });
        mark = page.value.end;
      } else if (!all && page) setLines(page);
      if (period === "live") timer = setTimeout(() => void go(query), 2_000);
    };
    void attempt(() => readingClock(link, node)).then(clock => { if (!isOver) void go(queryFor(service, period, date, "value" in clock ? clock.value.zone : ownZone())); });
    return () => { isOver = true; clearTimeout(timer); };
  }, [link, node, service, period, period === "date" ? date : ""]);
  return lines;
}

/** All that a host writes about itself, by service, by time and by word. @param service the one whose journal is shown, nothing for all of them */
export function JournalBlock({ services, service, set }: { services: Service[]; service: string | undefined; set: (service: string | undefined) => void }) {
  const { session: { link }, node } = useHost(), [period, setPeriod] = useState<Period>("live"), [date, setDate] = useState(today), [text, setText] = useState(""), [isCopied, setCopied] = useState(false), read = useJournal(link, node, service, period, date), query = text.trim().toLowerCase();
  const shown = (valueOf(read) ?? []).filter(({ program, message }) => !query || program.toLowerCase().includes(query) || message.toLowerCase().includes(query)), choices = services.map(own => ({ value: own.id, title: serviceWords(own).title })).sort((a, b) => a.title.localeCompare(b.title, "fr"));
  const copy = () => void navigator.clipboard.writeText(shown.map(plainLine).join("\n")).then(() => { setCopied(true); setTimeout(() => setCopied(false), 1_400); });
  return (
    <Block title="Journal">
      <div className={styles.filters}>
        <TextField label="Chercher dans le journal" value={text} set={setText} placeholder="Chercher" style={{ width: 220 }} />
        <Picker label="Service" value={service ?? ""} set={service => set(service || undefined)} choices={[{ value: "", title: "Tous les services" }, ...choices]} width={230} />
        <Picker label="Période" value={period} set={setPeriod} choices={periods} width={150} />
        {period === "date" && <TextField label="Jour" type="date" max={today()} value={date} set={date => date && setDate(date)} style={{ width: 150 }} />}
        <IconButton icon={isCopied ? Check : Copy} label="Copier ce qui est affiché" disabled={!shown.length} onClick={copy} />
      </div>
      {read && "failure" in read ? <div className={styles.empty}><Explanation>{read.failure}</Explanation></div>
        : shown.length ? <Lines key={`${service} ${period} ${date}`} lines={shown} />
        : <div className={styles.empty}><Empty icon={TextAlignStart} text={!read ? "Lecture…" : text ? `Aucune ligne ne contient « ${text} »` : "Rien d’écrit"} /></div>}
    </Block>
  );
}

const page = 1_500;
/** In three columns: when, who, what. The end stays in view while more comes, unless somebody has gone up to read. */
function Lines({ lines }: { lines: JournalLine[] }) {
  const box = useRef<HTMLDivElement>(null), isFollowing = useRef(true), [count, setCount] = useState(page), shown = lines.slice(-count);
  useLayoutEffect(() => {
    if (isFollowing.current && box.current) box.current.scrollTop = box.current.scrollHeight;
  }, [lines.length]);
  return (
    <div ref={box} className={styles.journal} tabIndex={0} role="log" aria-label="Journal" onScroll={({ currentTarget: { scrollTop, scrollHeight, clientHeight } }) => { isFollowing.current = scrollTop + clientHeight > scrollHeight - 24; }}>
      {lines.length > count && <Button weight="quiet" onClick={() => setCount(count + page)}>Voir les lignes d’avant</Button>}
      {shown.map((line, index) => (
        // Counted from the first: a line keeps its place while others come.
        <Fragment key={lines.length - shown.length + index}>
          {line.day && line.day !== shown[index - 1]?.day && <h4>{journalDay(line)}</h4>}
          {isRestart(line) ? <div className={styles.restart}>Le serveur a redémarré</div> : <div className={styles.line}><time>{line.time}</time><span title={line.program}>{line.program}</span><p style={{ color: toneOf(line) }}>{line.message}</p></div>}
        </Fragment>
      ))}
    </div>
  );
}
