import { Check, ChevronRight, ChevronsUpDown, HardDrive, LayoutGrid, List, LockOpen, type LucideIcon, Plus, Search, Server as Rack } from "lucide-react";
import { type CSSProperties, type KeyboardEvent, type ReactNode, useEffect, useId, useRef } from "react";
import type { Server } from "../../bridge.ts";
import { IconButton } from "../design/controls.tsx";
import { percent } from "../design/format.ts";
import { IconTile } from "../design/parts.tsx";
import { valueOf } from "../machines/file.ts";
import { essentials, type MachineTab, machineTabs, planTabs, sectionOf, tabWords } from "../machines/tabs.ts";
import type { Making } from "../newMachine/workshop.ts";
import { isSearching } from "../palette/Palette.tsx";
import { type Cluster, type Machine, share } from "../proxmox/cluster.ts";
import { inAWord } from "../servers/refusal.ts";
import type { Session } from "../servers/session.ts";
import { remembered, useStore } from "../store.ts";
import { machineIcon, standing } from "../words/machines.ts";
import { rowOf, sections, type Subject } from "./place.ts";
import { sectionWords } from "./sections.ts";
import { addStorage } from "../storages/adding.ts";
import styles from "./sidebar.module.css";

type Props = { session: Session; servers: Server[]; subject: Subject; open: (subject: Subject) => void; switchTo: (server: Server) => void; connect: () => void };

/** Which server, and what it holds. Whatever is chosen here is what the page is about. */
export function Sidebar({ session, servers, subject, open, switchTo, connect }: Props) {
  const { makings } = useStore(session.workshop.state), { cluster, tasks } = useStore(session.known), running = tasks.filter(task => !task.outcome).length;
  const row = (target: Subject, title: string, icon: LucideIcon, more: { tint?: string | undefined; detail?: string } = {}) => (
    <Row key={JSON.stringify(target)} title={title} icon={icon} isCurrent={rowOf(target) === rowOf(subject)} choose={() => open(target)} {...more} />
  );
  return (
    <nav className={styles.sidebar} onKeyDown={moveBetweenRows}>
      <div className={styles.top}>
        <Switcher session={session} servers={servers} switchTo={switchTo} connect={connect} />
        <IconButton icon={Search} label="Rechercher (Ctrl K)" isFilled={false} onClick={() => isSearching.set(true)} />
        {useStore(session.link.isRootIn) && <IconButton icon={LockOpen} label="Refermer l’accès root" isFilled={false} onClick={() => void session.link.leaveRoot()} />}
      </div>
      <div className={styles.scroller}>
        {row({ is: "server" }, "Vue d’ensemble", LayoutGrid)}
        {cluster && (
          <>
            <Group title="Machines" fold={folds.machines} add={{ title: "Nouvelle machine (Ctrl N)", perform: () => open({ is: "newMachine", tab: "summary" }) }}>
              <Draft session={session} subject={subject} open={open} />
              {[...cluster.machines.filter(({ id }) => !makings.some(({ number }) => number === id)).map(machine => ({ id: machine.id, row: <MachineRows key={machine.id} session={session} cluster={cluster} machine={machine} subject={subject} open={open} /> })), ...makings.map(making => ({ id: making.number, row: <MakingRow key={making.number} making={making} subject={subject} open={open} /> }))].sort((a, b) => a.id - b.id).map(({ row }) => row)}
            </Group>
            <Group title="Stockages" fold={folds.storages} add={{ title: "Ajouter un stockage", perform: () => addStorage(session) }}>
              {cluster.storages.map(({ id, name, usage }) => row({ is: "storage", id }, name, HardDrive, { detail: usage ? percent(share(usage)) : "Absent" }))}
            </Group>
            <Group title="Serveur" fold={folds.host}>
              {sections.map(section => row({ is: "host", section }, sectionWords[section].title, sectionWords[section].icon))}
            </Group>
          </>
        )}
      </div>
      <div className={styles.foot}>{row({ is: "tasks" }, "Toutes les tâches", List, running ? { tint: "var(--accent)", detail: String(running) } : {})}</div>
    </nav>
  );
}

/** The machine being prepared, for as long as somebody looks at it or has put something in it. */
function Draft({ session, subject, open }: Pick<Props, "session" | "subject" | "open">) {
  const { draft } = useStore(session.workshop.state), { kind } = useStore(draft.state), isOpen = subject.is === "newMachine";
  useStore(draft.files[kind].state);
  useEffect(() => {
    const press = (event: PressedKey) => {
      if (event.key.toLowerCase() !== "n" || !(event.ctrlKey || event.metaKey) || event.altKey || event.shiftKey) return;
      event.preventDefault();
      open({ is: "newMachine", tab: "summary" });
    };
    window.addEventListener("keydown", press);
    return () => window.removeEventListener("keydown", press);
  }, [open]);
  if (!isOpen && !draft.isWorthKeeping) return null;
  return (
    <div className={isOpen ? styles.opened : undefined}>
      <Row title={draft.name || "Nouvelle machine"} icon={machineIcon(draft.machine)} tint="var(--accent)" isHead={isOpen} isCurrent={false} choose={() => open({ is: "newMachine", tab: "summary" })} />
      {isOpen && planTabs.map(tab => <Row key={tab} title={tab === "summary" ? essentials.title : tabWords[tab].title} icon={tab === "summary" ? essentials.icon : tabWords[tab].icon} isCurrent={subject.tab === tab} choose={() => open({ is: "newMachine", tab })} />)}
    </div>
  );
}

/** One that has been asked for, and is not there yet. */
function MakingRow({ making, subject, open }: { making: Making } & Pick<Props, "subject" | "open">) {
  const { recipe: { machine }, stage } = useStore(making.state);
  return <Row title={machine.name} icon={machineIcon(machine)} tint={stage.is === "failed" ? "var(--danger)" : stage.is === "numberTaken" ? "var(--warning)" : "var(--accent)"} detail={String(machine.id)} isCurrent={subject.is === "machine" && subject.id === machine.id} choose={() => open({ is: "machine", id: machine.id, tab: "summary" })} />;
}

/** A machine and, when it is the one on show, its sections under its name. */
function MachineRows({ session, cluster, machine, subject, open }: Pick<Props, "session" | "subject" | "open"> & { cluster: Cluster; machine: Machine }) {
  const state = useStore(session.file(machine.id).state), isOpen = subject.is === "machine" && subject.id === machine.id, box = useRef<HTMLDivElement>(null);
  const edited = new Set(Object.keys(state.edits).map(option => sectionOf(option, machine.kind))), counts: Partial<Record<MachineTab, number | undefined>> = { snapshots: valueOf(state.snapshots)?.length, backups: valueOf(state.backups)?.length };
  // The search may lead to something further down.
  useEffect(() => {
    if (isOpen) box.current?.scrollIntoView({ block: "nearest", behavior: "smooth" });
  }, [isOpen]);
  useEffect(() => {
    if (!isOpen) return;
    const press = (event: PressedKey) => {
      const tab = machineTabs[Number(event.key) - 1];
      if (!tab || !(event.ctrlKey || event.metaKey) || event.altKey || event.shiftKey) return;
      event.preventDefault();
      open({ is: "machine", id: machine.id, tab });
    };
    window.addEventListener("keydown", press);
    return () => window.removeEventListener("keydown", press);
  }, [isOpen, machine.id, open]);
  // From one machine to the next, the section stays the same: they can be compared.
  const show = () => open({ is: "machine", id: machine.id, tab: subject.is === "machine" && !isOpen ? subject.tab : "summary" });
  return (
    <div ref={box} className={isOpen ? styles.opened : undefined}>
      <Row title={machine.name} icon={machineIcon(machine)} tint={standing(machine, cluster).tint} detail={String(machine.id)} isMarked={!isOpen && edited.size > 0} isHead={isOpen} isCurrent={false} choose={show} />
      {isOpen && machineTabs.map((tab, index) => (
        <Row key={tab} title={tabWords[tab].title} icon={tabWords[tab].icon} help={`Ctrl ${index + 1}`} isMarked={edited.has(tab)} isCurrent={subject.tab === tab} choose={() => open({ is: "machine", id: machine.id, tab })} {...(counts[tab] ? { detail: String(counts[tab]) } : {})} />
      ))}
    </div>
  );
}
type PressedKey = globalThis.KeyboardEvent;

const fold = (group: string) => remembered<"open" | "closed">(`sidebar.${group}`, "open");
const folds = { machines: fold("machines"), storages: fold("storages"), host: fold("host") };

/** Rows under a title that folds them. */
function Group({ title, fold, add, children }: { title: string; fold: (typeof folds)["machines"]; add?: { title: string; perform: () => void }; children: ReactNode }) {
  const isOpen = useStore(fold) === "open";
  return (
    <div className={styles.group}>
      <div className={styles.caption} data-open={isOpen}>
        <button type="button" className={styles.fold} aria-expanded={isOpen} onClick={() => fold.set(isOpen ? "closed" : "open")}>
          {title}
          <ChevronRight size={12} strokeWidth={2.5} aria-hidden />
        </button>
        {add && <IconButton icon={Plus} label={add.title} isFilled={false} onClick={add.perform} />}
      </div>
      <div className={styles.folded}>
        <div>{children}</div>
      </div>
    </div>
  );
}

/** Something to go to. @property isMarked something in there has been changed and not applied @property isHead it is the name of what shows under it */
type RowProps = { title: string; icon: LucideIcon; tint?: string | undefined; detail?: string; help?: string; isMarked?: boolean; isHead?: boolean; isCurrent: boolean; choose: () => void };

function Row({ title, icon: Icon, tint, detail, help, isMarked, isHead, isCurrent, choose }: RowProps) {
  return (
    <button type="button" data-row className={`${styles.row} ${isHead ? styles.head : ""}`} title={help} aria-current={isCurrent ? "page" : undefined} style={(tint ? { "--tint": tint } : {}) as CSSProperties} onClick={choose}>
      <Icon size={16} strokeWidth={1.9} aria-hidden />
      <span>{title}</span>
      {isMarked && <i role="img" aria-label="Modifié" />}
      {detail && <span>{detail}</span>}
    </button>
  );
}

/** The arrows go from one row to the next, whatever group it is in. */
function moveBetweenRows(event: KeyboardEvent<HTMLElement>): void {
  const step = { ArrowUp: -1, ArrowDown: 1 }[event.key];
  if (!step) return;
  const rows = [...event.currentTarget.querySelectorAll<HTMLElement>("[data-row]")].filter(row => row.checkVisibility({ visibilityProperty: true }));
  const next = rows[rows.indexOf(document.activeElement as HTMLElement) + step];
  if (!next) return;
  event.preventDefault();
  next.focus();
  next.click();
}

/** The server on show, and the way to another. */
function Switcher({ session, servers, switchTo, connect }: Pick<Props, "session" | "servers" | "switchTo" | "connect">) {
  const { failure } = useStore(session.known), menu = useRef<HTMLDivElement>(null), id = useId(), anchor = { anchorName: "--switcher" } as CSSProperties;
  const leave = (next: () => void) => () => {
    menu.current?.hidePopover();
    next();
  };
  return (
    <>
      <button type="button" className={styles.switcher} style={anchor} popoverTarget={id}>
        <span className={styles.emblem}>
          <Rack size={16} strokeWidth={2.2} aria-hidden />
        </span>
        <span className={styles.name}>
          <span>{session.server.name}</span>
          {failure && <span>{inAWord(failure)}</span>}
        </span>
        <ChevronsUpDown size={13} strokeWidth={2.2} aria-hidden />
      </button>
      <div ref={menu} id={id} popover="auto" className={styles.menu} style={{ positionAnchor: "--switcher" } as CSSProperties}>
        {servers.map(server => (
          <button key={server.id} type="button" className={styles.entry} onClick={leave(() => switchTo(server))}>
            <IconTile icon={Rack} {...(server.id === session.server.id ? { tint: failure ? "var(--danger)" : "var(--good)" } : {})} />
            <span className={styles.name}>
              <span>{server.name}</span>
              <span style={{ color: "var(--secondary)" }}>{server.address}</span>
            </span>
            {server.id === session.server.id && <Check size={15} strokeWidth={2.5} aria-hidden />}
          </button>
        ))}
        <button type="button" className={styles.entry} onClick={leave(connect)}>
          <IconTile icon={Plus} />
          Connecter un serveur
        </button>
      </div>
    </>
  );
}

