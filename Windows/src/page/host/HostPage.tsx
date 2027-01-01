import type { Cluster } from "../proxmox/cluster.ts";
import type { Known, Session } from "../servers/session.ts";
import type { Section, Subject } from "../shell/place.ts";
import { useStore } from "../store.ts";
import { AccountsPage } from "./accounts/AccountsPage.tsx";
import { BackupJobsPage } from "./backups/BackupJobsPage.tsx";
import { HostConsolePage } from "./console/HostConsolePage.tsx";
import { DisksPage } from "./disks/DisksPage.tsx";
import { ServerFirewallPage } from "./firewall/ServerFirewallPage.tsx";
import { HostContext } from "./host.ts";
import { chosenHost } from "./HostFrame.tsx";
import { NetworkPage } from "./network/NetworkPage.tsx";
import { NotificationsPage } from "./notifications/NotificationsPage.tsx";
import { SystemPage } from "./system/SystemPage.tsx";
import { UpdatesPage } from "./updates/UpdatesPage.tsx";

/** The page of one section of the server. When there are several hosts, the one it is about is chosen in its header. */
export function HostPage({ session, known, cluster, section, open }: { session: Session; known: Known; cluster: Cluster; section: Section; open: (subject: Subject) => void }) {
  const chosen = useStore(chosenHost), node = (cluster.nodes.find(({ id }) => id === chosen) ?? cluster.nodes[0])?.id ?? "";
  // What was read or half typed belongs to one page of one host.
  return <HostContext value={{ session, known, cluster, node, open }}><Part key={`${session.server.id} ${node} ${section}`} section={section} /></HostContext>;
}

function Part({ section }: { section: Section }) {
  switch (section) {
    case "console": return <HostConsolePage />;
    case "network": return <NetworkPage />;
    case "disks": return <DisksPage />;
    case "firewall": return <ServerFirewallPage />;
    case "accounts": return <AccountsPage />;
    case "backups": return <BackupJobsPage />;
    case "notifications": return <NotificationsPage />;
    case "updates": return <UpdatesPage />;
    case "system": return <SystemPage />;
  }
}
