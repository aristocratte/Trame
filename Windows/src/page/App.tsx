import { Server as Rack } from "lucide-react";
import { useEffect, useState } from "react";
import type { Server } from "../bridge.ts";
import { Button } from "./design/buttons.tsx";
import { Mended } from "./design/Mended.tsx";
import { Sheet } from "./design/overlays.tsx";
import type { Cluster } from "./proxmox/cluster.ts";
import { Explanation, IconTile, PageHeader } from "./design/parts.tsx";
import { ConsoleWindow, placeIn } from "./machines/console/ConsoleWindow.tsx";
import { HostPage } from "./host/HostPage.tsx";
import { MachinePage } from "./machines/MachinePage.tsx";
import { MakingPage } from "./newMachine/MakingPage.tsx";
import { NewMachinePage } from "./newMachine/NewMachinePage.tsx";
import { NewsDesk } from "./news/news.ts";
import { OverviewPage } from "./overview/OverviewPage.tsx";
import { Palette, PaletteKey } from "./palette/Palette.tsx";
import { ConnectionPage } from "./servers/connection/ConnectionPage.tsx";
import { RootSheet } from "./servers/RootSheet.tsx";
import { lossesOf } from "./servers/losses.ts";
import { explain, inAWord, wantsSignIn } from "./servers/refusal.ts";
import { type Servers, ServersContext, useServers } from "./servers/servers.ts";
import { type Known, Session } from "./servers/session.ts";
import { appearance, told } from "./settings/settings.ts";
import { SettingsSheet } from "./settings/SettingsSheet.tsx";
import { Page } from "./shell/Page.tsx";
import type { Subject } from "./shell/place.ts";
import { Sidebar } from "./shell/Sidebar.tsx";
import styles from "./shell/window.module.css";
import { adding } from "./storages/adding.ts";
import { StoragePage } from "./storages/StoragePage.tsx";
import { StorageSheet } from "./storages/StorageSheet.tsx";
import { remembered, useStore } from "./store.ts";
import { TasksPage } from "./tasks/TasksPage.tsx";

const lastServer = remembered<string>("server", "");
/** What this window is about, when it is only about one console. */
const own = placeIn(location.hash);

/** What is known of each server, and what is open on it: switching to another closes nothing. */
const sessions = new Map<string, Session>();
function sessionOf(server: Server): Session {
  const session = sessions.get(server.id) ?? new Session(server);
  session.server = server;
  sessions.set(server.id, session);
  return session;
}

/** The servers of this computer, or the way into the first one. */
export function App() {
  const [list, setList] = useState<Server[]>(), /** On the way into one: another, or one of the list again. */ [entry, setEntry] = useState<{ again?: Server | undefined }>(), chosen = useStore(lastServer);
  useEffect(() => void window.trame.servers().then(setList), []);
  if (!list) return null;
  if (own) {
    const server = list.find(({ id }) => id === own.server);
    return server && <ConsoleWindow server={server} machine={own.machine} />;
  }

  const server = list.find(({ id }) => id === chosen) ?? list[0];
  const enter = async ({ id }: Server) => {
    setList(await window.trame.servers());
    lastServer.set(id);
    setEntry(undefined);
    void sessions.get(id)?.refresh();
  };
  const servers: Servers = {
    list, sessionOf, show: ({ id }) => lastServer.set(id), connect: again => setEntry({ again }), rename: async ({ id }, name) => setList(await window.trame.rename(id, name)),
    forget: async ({ id }) => {
      sessions.get(id)?.consoles.close();
      sessions.delete(id);
      setList(list.filter(server => server.id !== id));
      await window.trame.forget(id);
    },
  };
  return (
    <ServersContext value={servers}>
      <Following servers={servers} />
      <SettingsSheet />
      {!server || entry ? <ConnectionPage key={entry?.again?.id ?? ""} again={entry?.again} enter={enter} leave={server && (() => setEntry(undefined))} /> : <Window key={server.id} server={server} />}
    </ServersContext>
  );
}

/** Keeps every server up to date, whichever one is on show, and tells what happens there to whoever looks elsewhere. */
function Following({ servers }: { servers: Servers }) {
  const { list, show } = servers, looks = useStore(appearance);
  useEffect(() => {
    const ends = list.map(server => {
      const session = sessionOf(server), desk = new NewsDesk();
      const stops = [session.follow(), session.known.watch(() => {
        for (const { kind, title, detail, place } of desk.hear(session.server.name, session.known.get())) {
          if (told[kind].get() === "on") void window.trame.notify(title, detail, kind === "done").then(isWanted => { if (isWanted) { show(server); session.place.set(place); } });
        }
      })];
      return () => stops.forEach(stop => stop());
    });
    return () => ends.forEach(end => end());
  }, [list.map(({ id }) => id).join()]);
  useEffect(() => window.trame.beforeClosing(() => lossesOf(sessions.values())), []);
  useEffect(() => void window.trame.setAppearance(looks), [looks]);
  return null;
}

/** What there is on the left, the page about one of them on the right. */
function Window({ server }: { server: Server }) {
  const session = sessionOf(server), known = useStore(session.known), subject = useStore(session.place), open = session.place.set;
  useEffect(() => {
    session.isOnShow.set(true);
    return () => session.isOnShow.set(false);
  }, [session]);
  return (
    <div className={styles.window}>
      <Sidebar session={session} subject={subject} open={open} />
      <div className={styles.strip} />
      <RootSheet link={session.link} server={server.name} />
      <PaletteKey />
      {known.cluster && <NewStorage cluster={known.cluster} />}
      {known.cluster && <Palette session={session} known={known} cluster={known.cluster} subject={subject} open={open} />}
      <main className={styles.pane}><Mended about={subject}>{known.cluster ? <PageAbout session={session} known={{ ...known, cluster: known.cluster }} subject={subject} open={open} /> : <Waiting server={server} known={known} />}</Mended></main>
    </div>
  );
}

function PageAbout({ session, known, subject, open }: { session: Session; known: Known & { cluster: NonNullable<Known["cluster"]> }; subject: Subject; open: (subject: Subject) => void }) {
  const { cluster } = known, { makings } = useStore(session.workshop.state);
  switch (subject.is) {
    case "machine": {
      const making = makings.find(({ number }) => number === subject.id);
      if (making) return <MakingPage session={session} making={making} />;
      const machine = cluster.machines.find(({ id }) => id === subject.id);
      if (!machine) break;
      return <MachinePage session={session} cluster={cluster} machine={machine} subject={subject} open={open} />;
    }
    case "storage": {
      const storage = cluster.storages.find(({ id }) => id === subject.id);
      if (storage) return <StoragePage key={storage.id} session={session} known={known} cluster={cluster} storage={storage} open={open} />;
      break;
    }
    case "host": return <HostPage session={session} known={known} cluster={cluster} section={subject.section} open={open} />;
    case "tasks": return <TasksPage link={session.link} tasks={known.tasks} cluster={cluster} opened={subject.task} open={open} />;
    case "newMachine": return <NewMachinePage session={session} known={known} cluster={cluster} subject={subject} open={open} />;
  }
  // Something that has just been deleted leaves the server in its place.
  return <OverviewPage session={session} known={known} cluster={cluster} open={open} />;
}

function NewStorage({ cluster }: { cluster: Cluster }) {
  const asked = useStore(adding), close = () => adding.set(undefined);
  if (!asked) return null;
  return "failure" in asked ? <Sheet icon={Rack} title="Impossible de lire les stockages" close={close}><Explanation>{asked.failure}</Explanation></Sheet> : <StorageSheet session={asked.session} cluster={cluster} sleeping={asked.sleeping} close={close} />;
}

/** In place of the pages of a server that has not answered yet. They come by themselves. */
function Waiting({ server, known: { failure } }: { server: Server; known: Known }) {
  const { connect } = useServers();
  return (
    <Page header={<PageHeader tile={<IconTile icon={Rack} tint={failure && "var(--danger)"} side={42} />} title={server.name} state={failure ? { text: inAWord(failure), tint: "var(--danger)" } : undefined} facts={[server.address, server.user]}>{failure && wantsSignIn(failure) && <Button weight="primary" onClick={() => connect(server)}>Se reconnecter</Button>}</PageHeader>}>
      {failure && <Explanation>{explain(failure)}</Explanation>}
    </Page>
  );
}
