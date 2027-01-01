import { Check, ChevronsUpDown, CircleMinus, KeyRound, LogIn, Pencil, Plus, Server as Rack, Settings } from "lucide-react";
import { type CSSProperties, useId, useRef, useState } from "react";
import type { Server } from "../../bridge.ts";
import { CheckedField } from "../design/controls.tsx";
import { MoreMenu, Sheet } from "../design/overlays.tsx";
import { Fact, IconTile, Rows } from "../design/parts.tsx";
import { isSetting } from "../settings/settings.ts";
import { useStore } from "../store.ts";
import styles from "../shell/sidebar.module.css";
import { counted, withDe } from "../words/french.ts";
import { inAWord } from "./refusal.ts";
import { type Servers, useServers } from "./servers.ts";
import type { Session } from "./session.ts";

/** The server on show, and the way to another. */
export function ServerMenu({ session }: { session: Session }) {
  const servers = useServers(), { failure } = useStore(session.known), menu = useRef<HTMLDivElement>(null), id = useId(), anchor = { anchorName: "--switcher" } as CSSProperties, [asked, ask] = useState<{ is: "rename" | "forget"; server: Server }>();
  const leave = (next: () => void) => () => {
    menu.current?.hidePopover();
    next();
  };
  return (
    <>
      <button type="button" className={styles.switcher} style={anchor} popoverTarget={id}>
        <span className={styles.emblem}><Rack size={16} strokeWidth={2.2} aria-hidden /></span>
        <span className={styles.name}>
          <span>{session.server.name}</span>
          {failure && <span>{inAWord(failure)}</span>}
        </span>
        <ChevronsUpDown size={13} strokeWidth={2.2} aria-hidden />
      </button>
      <div ref={menu} id={id} popover="auto" className={styles.menu} style={{ positionAnchor: "--switcher" } as CSSProperties}>
        {servers.list.map(server => <ServerRow key={server.id} session={servers.sessionOf(server)} isCurrent={server.id === session.server.id} choose={leave(() => servers.show(server))} signInAgain={leave(() => servers.connect(server))} ask={is => leave(() => ask({ is, server }))()} />)}
        <button type="button" className={styles.entry} onClick={leave(() => servers.connect())}><IconTile icon={Plus} tint="var(--accent)" />Connecter un serveur…</button>
        <button type="button" className={styles.entry} title="Ctrl ," onClick={leave(() => isSetting.set(true))}><IconTile icon={Settings} />Réglages</button>
      </div>
      {asked?.is === "rename" && <RenameSheet server={asked.server} servers={servers} close={() => ask(undefined)} />}
      {asked?.is === "forget" && <ForgetSheet server={asked.server} servers={servers} close={() => ask(undefined)} />}
    </>
  );
}

/** How it is, whichever one is on show. */
function ServerRow({ session, isCurrent, choose, signInAgain, ask }: { session: Session; isCurrent: boolean; choose: () => void; signInAgain: () => void; ask: (is: "rename" | "forget") => void }) {
  const { server } = session, { cluster, failure, hosts } = useStore(session.known), version = hosts[cluster?.nodes[0]?.id ?? ""]?.version;
  const summary = failure ? inAWord(failure) : [version && `Proxmox VE ${version}`, cluster && counted(cluster.machines.length, "machine")].filter(Boolean).join(", ") || server.address;
  return (
    <div className={styles.server}>
      <button type="button" className={styles.entry} aria-current={isCurrent ? "true" : undefined} title={server.address} onClick={choose}>
        <IconTile icon={Rack} tint={failure ? "var(--danger)" : cluster && "var(--good)"} />
        <span className={styles.name}>
          <span>{server.name}</span>
          <span style={{ color: "var(--secondary)" }}>{summary}</span>
        </span>
        {isCurrent && <Check size={15} strokeWidth={2.5} aria-hidden />}
      </button>
      <MoreMenu label={`Commandes ${withDe(server.name)}`} isFilled={false} families={[[{ title: "Renommer…", icon: Pencil, choose: () => ask("rename") }, { title: "Se reconnecter…", icon: LogIn, choose: signInAgain }], [{ title: "Oublier…", icon: CircleMinus, isDangerous: true, choose: () => ask("forget") }]]} />
    </div>
  );
}

function RenameSheet({ server, servers, close }: { server: Server; servers: Servers; close: () => void }) {
  const [name, setName] = useState(server.name), wanted = name.trim(), isTaken = servers.list.some(other => other !== server && other.name.localeCompare(wanted, "fr", { sensitivity: "base" }) === 0);
  return <Sheet icon={Pencil} title="Nom du serveur" confirmation="Renommer" isReady={!!wanted && wanted !== server.name} width={420} close={close} confirm={() => void servers.rename(server, wanted)}><CheckedField label="Nom du serveur" value={name} set={setName} maxLength={40} flaw={isTaken ? "Un autre serveur porte déjà ce nom" : undefined} /></Sheet>;
}

/** Takes a server off the list, with what the app had left on this computer and on the server. */
const ForgetSheet = ({ server, servers, close }: { server: Server; servers: Servers; close: () => void }) => (
  <Sheet icon={CircleMinus} title={`Oublier ${server.name}`} confirmation="Oublier" isDangerous width={460} close={close} confirm={() => void servers.forget(server)}>
    <dl style={{ margin: 0 }}>
      <Fact icon={KeyRound} title="Son jeton">Supprimé d’ici et du serveur</Fact>
      <Fact icon={Rack} title="Ses machines">Inchangées</Fact>
    </dl>
  </Sheet>
);
