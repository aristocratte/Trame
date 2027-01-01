import { FileText, Globe, Network, Search, Server } from "lucide-react";
import { useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { CheckedField, Paragraph, Titled } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { Explanation, Fact } from "../../design/parts.tsx";
import { areOfTailscale, type HostsFile, type NameServers, readingHostsFile, readingNameServers, setNameServers, writeHostsFile } from "../../proxmox/hostNames.ts";
import { useHost } from "../host.ts";
import { DeskBlock, useBlock } from "./block.tsx";
import styles from "./system.module.css";
import { domainFlaw, hostsCheck, nameServerFlaw } from "./words.ts";

/** What a host is called, and whom it asks for the names of the others. */
export function NamesBlock() {
  const { node } = useHost(), desk = useBlock(readingNameServers), [edited, edit] = useState<NameServers>();
  const save = (servers: NameServers) => void desk.send((link, node) => setNameServers(link, node, servers), { correct: () => edit(servers) });
  return (
    <>
      <DeskBlock title="Noms" desk={desk} actions={servers => <Button onClick={() => edit(servers)}>Modifier</Button>}>
        {servers => (
          <dl className={styles.facts}>
            <Fact icon={Server} title="Nom">{node}</Fact>
            <Fact icon={Globe} title="Domaine">{servers.domain || "Aucun"}</Fact>
            <Fact icon={Search} title="DNS">{servers.addresses.join(", ") || "Aucun"}</Fact>
            {areOfTailscale(servers) && <Fact icon={Network} title="Tenus par" help="Tailscale écrit lui-même ces réglages, et remettrait les siens">Tailscale</Fact>}
          </dl>
        )}
      </DeskBlock>
      {edited && <NameServersSheet servers={edited} close={() => edit(undefined)} save={save} />}
    </>
  );
}
/** The DNS servers, in the order they are asked. Proxmox has room for three. */
function NameServersSheet({ servers, close, save }: { servers: NameServers; close: () => void; save: (servers: NameServers) => void }) {
  const [domain, setDomain] = useState(servers.domain), [addresses, setAddresses] = useState([0, 1, 2].map(index => servers.addresses[index] ?? ""));
  return (
    <Sheet icon={Search} title="DNS et domaine" confirmation="Enregistrer" isReady={addresses.some(Boolean)} width={480} close={close} confirm={() => save({ addresses: addresses.filter(Boolean), domain })}>
      {areOfTailscale(servers) && <p style={{ color: "var(--warning)" }}>{"Tailscale écrit lui-même ces réglages\u00A0: il remettra sans doute les siens."}</p>}
      <Titled title="Serveurs DNS, dans l’ordre">{addresses.map((address, index) => <CheckedField key={index} label={`Serveur DNS ${index + 1}`} value={address} set={text => setAddresses(addresses.with(index, text.trim()))} placeholder={["1.1.1.1", "9.9.9.9", "En secours"][index]} flaw={nameServerFlaw(address)} />)}</Titled>
      <Titled title="Domaine"><CheckedField label="Domaine" title="Ajouté aux noms sans point&nbsp;: nas devient nas.lan" value={domain} set={text => setDomain(text.trim())} placeholder="lan" flaw={domainFlaw(domain)} /></Titled>
    </Sheet>
  );
}

/** The file `/etc/hosts`: names the host knows without asking anyone. */
export function HostsBlock() {
  const { node } = useHost(), desk = useBlock(readingHostsFile), /** What is typed, over what was read. */ [edited, edit] = useState<{ text: string; known: HostsFile }>();
  // What has been read again meanwhile is what the next attempt goes over.
  const save = (text: string, known: HostsFile) => void desk.send((link, node) => writeHostsFile(link, node, text, known), { correct: () => edit({ text, known: desk.value ?? known }) });
  return (
    <>
      <DeskBlock title="Fichier hosts" desk={desk} actions={file => <Button onClick={() => edit({ text: file.text, known: file })}>Modifier</Button>}>{file => <pre className={styles.file}>{file.text.trim()}</pre>}</DeskBlock>
      {edited && <HostsSheet host={node} text={edited.text} close={() => edit(undefined)} save={text => save(text, edited.known)} />}
    </>
  );
}
function HostsSheet({ host, text: first, close, save }: { host: string; text: string; close: () => void; save: (text: string) => void }) {
  const [text, setText] = useState(first), { faults, danger } = hostsCheck(text, host);
  return (
    <Sheet icon={FileText} title="Fichier hosts" confirmation={danger ? "Enregistrer quand même" : "Enregistrer"} isReady={!faults.length && text !== first} isDangerous={!!danger} width={640} close={close} confirm={() => save(text)}>
      <Paragraph label="Fichier hosts" isCode rows={14} value={text} set={setText} />
      {[...(danger ? [danger] : []), ...faults].map(reason => <Explanation key={reason}>{reason}</Explanation>)}
    </Sheet>
  );
}
