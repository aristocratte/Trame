import { Clock, Server as Rack } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import type { Server } from "../bridge.ts";
import { Sheet } from "./design/overlays.tsx";
import type { Cluster } from "./proxmox/cluster.ts";
import { Empty, Explanation, IconTile, PageHeader } from "./design/parts.tsx";
import { ConsoleWindow, placeIn } from "./machines/console/ConsoleWindow.tsx";
import { MachinePage } from "./machines/MachinePage.tsx";
import { MakingPage } from "./newMachine/MakingPage.tsx";
import { NewMachinePage } from "./newMachine/NewMachinePage.tsx";
import { OverviewPage } from "./overview/OverviewPage.tsx";
import { Palette, PaletteKey } from "./palette/Palette.tsx";
import { ConnectionPage } from "./servers/connection/ConnectionPage.tsx";
import { RootSheet } from "./servers/RootSheet.tsx";
import { explain } from "./servers/refusal.ts";
import { type Known, Session } from "./servers/session.ts";
import { Page } from "./shell/Page.tsx";
import type { Subject } from "./shell/place.ts";
import { Sidebar } from "./shell/Sidebar.tsx";
import { sectionWords } from "./shell/sections.ts";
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
  const known = sessions.get(server.id), session = known?.server.name === server.name ? known : new Session(server);
  if (known !== session) known?.consoles.close();
  sessions.set(server.id, session);
  return session;
}

/** The servers of this computer, or the way into the first one. */
export function App() {
  const [servers, setServers] = useState<Server[]>(), [isConnecting, setConnecting] = useState(false), chosen = useStore(lastServer);
  useEffect(() => void window.trame.servers().then(setServers), []);
  if (!servers) return null;
  if (own) {
    const server = servers.find(({ id }) => id === own.server);
    return server && <ConsoleWindow server={server} machine={own.machine} />;
  }

  const server = servers.find(({ id }) => id === chosen) ?? servers[0];
  const enter = async ({ id }: Server) => {
    setServers(await window.trame.servers());
    lastServer.set(id);
    setConnecting(false);
  };
  if (!server || isConnecting) return <ConnectionPage enter={enter} leave={server && (() => setConnecting(false))} />;
  return <Window key={server.id} server={server} servers={servers} switchTo={({ id }) => lastServer.set(id)} connect={() => setConnecting(true)} />;
}

/** What there is on the left, the page about one of them on the right. */
function Window({ server, servers, switchTo, connect }: { server: Server; servers: Server[]; switchTo: (server: Server) => void; connect: () => void }) {
  const session = useMemo(() => sessionOf(server), [server]), known = useStore(session.known), subject = useStore(session.place), open = session.place.set;
  useEffect(() => session.follow(), [session]);
  return (
    <div className={styles.window}>
      <Sidebar session={session} servers={servers} subject={subject} open={open} switchTo={switchTo} connect={connect} />
      <div className={styles.strip} />
      <RootSheet link={session.link} server={server.name} />
      <PaletteKey />
      {known.cluster && <NewStorage cluster={known.cluster} />}
      {known.cluster && <Palette session={session} known={known} cluster={known.cluster} subject={subject} open={open} />}
      <main className={styles.pane}>{known.cluster ? <PageAbout session={session} known={{ ...known, cluster: known.cluster }} subject={subject} open={open} /> : <Waiting server={server} known={known} />}</main>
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
    case "host": return <Later icon={sectionWords[subject.section].icon} title={sectionWords[subject.section].title} facts={[session.server.name]} />;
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

/** A page this version does not have yet. */
const Later = ({ icon, tint, ...header }: { icon: typeof Rack; tint?: string | undefined; title: string; state?: { text: string; tint: string }; facts: string[] }) => (
  <Page header={<PageHeader tile={<IconTile icon={icon} tint={tint} side={42} />} {...header} />}>
    <Empty icon={Clock} text="Cette page n’est pas encore dans la version Windows" />
  </Page>
);

/** In place of the pages of a server that has not answered yet. They come by themselves. */
const Waiting = ({ server, known: { failure } }: { server: Server; known: Known }) => (
  <Page
    header={<PageHeader tile={<IconTile icon={Rack} tint={failure && "var(--danger)"} side={42} />} title={server.name} state={failure ? { text: "Injoignable", tint: "var(--danger)" } : undefined} facts={[server.address, server.user]} />}
  >
    {failure && <Explanation>{explain(failure)}</Explanation>}
  </Page>
);
