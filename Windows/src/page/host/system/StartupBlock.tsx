import { Hourglass, MemoryStick, Power, Sunrise } from "lucide-react";
import { useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { Advanced, AnswerRow, CheckedField, NumberField, Pair, TextField, Titled } from "../../design/controls.tsx";
import { coarse } from "../../design/format.ts";
import { Sheet } from "../../design/overlays.tsx";
import { Fact } from "../../design/parts.tsx";
import { hardwareAddressFlaw, tidyHardwareAddress } from "../../machines/hardware/cards.ts";
import { type HostStartup, readingStartup, setStartup } from "../../proxmox/hostStartup.ts";
import { hostFlaw } from "../../proxmox/typed.ts";
import { useHost } from "../host.ts";
import { DeskBlock, useBlock } from "./block.tsx";
import styles from "./system.module.css";

/** What a host does as it starts, and when it takes memory back from its machines. */
export function StartupBlock() {
  // Another host sends the call: one alone cannot be woken this way.
  const canBeWoken = useHost().cluster.nodes.length > 1, desk = useBlock(readingStartup), [edited, edit] = useState<HostStartup>();
  const save = (startup: HostStartup) => void desk.send((link, node) => setStartup(link, node, startup), { correct: () => edit({ ...startup, digest: desk.value?.digest }) });
  return (
    <>
      <DeskBlock title="Démarrage" desk={desk} actions={startup => <Button onClick={() => edit(startup)}>Modifier</Button>}>
        {({ delay, memoryTarget, wakeAddress }) => (
          <dl className={styles.facts}>
            <Fact icon={Hourglass} title="Machines">{delay ? `${coarse(delay)} après le serveur` : "Dès que le serveur est prêt"}</Fact>
            <Fact icon={MemoryStick} title="Mémoire" help="Au-delà, les VM dont la mémoire est ajustable en rendent">{`Reprise dès ${memoryTarget}\u00A0%`}</Fact>
            {(canBeWoken || wakeAddress) && <Fact icon={Sunrise} title="Réveil">{wakeAddress || "Impossible à distance"}</Fact>}
          </dl>
        )}
      </DeskBlock>
      {edited && <StartupSheet startup={edited} canBeWoken={canBeWoken} close={() => edit(undefined)} save={save} />}
    </>
  );
}
function StartupSheet({ startup: first, canBeWoken, close, save }: { startup: HostStartup; canBeWoken: boolean; close: () => void; save: (startup: HostStartup) => void }) {
  const [startup, set] = useState(first), edit = (news: Partial<HostStartup>) => set({ ...startup, ...news }), { wakeAddress, wakeInterface, wakeBroadcast } = startup;
  const wake = (
    <>
      <Titled title={"Réveil par le réseau\u00A0: adresse MAC de sa carte"}><CheckedField label="Adresse MAC" title="Wake-on-LAN" value={wakeAddress} set={wakeAddress => edit({ wakeAddress })} placeholder="Aucun réveil" flaw={wakeAddress ? hardwareAddressFlaw(wakeAddress) : undefined} /></Titled>
      {wakeAddress && (
        <Pair>
          <Titled title="Envoyé par"><TextField label="Envoyé par" value={wakeInterface} set={wakeInterface => edit({ wakeInterface })} placeholder="La sortie habituelle" /></Titled>
          <Titled title="Envoyé à"><CheckedField label="Envoyé à" value={wakeBroadcast} set={text => edit({ wakeBroadcast: text.trim() })} placeholder="255.255.255.255" flaw={hostFlaw(4, wakeBroadcast)} /></Titled>
        </Pair>
      )}
    </>
  );
  return (
    <Sheet icon={Power} title="Démarrage" confirmation="Enregistrer" isReady={JSON.stringify(startup) !== JSON.stringify(first)} close={close} confirm={() => save({ ...startup, wakeAddress: wakeAddress && tidyHardwareAddress(wakeAddress) })}>
      <div>
        <AnswerRow icon={Hourglass} title="Attendre avant de démarrer les machines"><NumberField label="Attendre avant de démarrer les machines" value={startup.delay} set={delay => edit({ delay: delay ?? 0 })} unit="s" max={300} canBeEmpty={false} /></AnswerRow>
        <AnswerRow icon={MemoryStick} title="Reprendre de la mémoire aux VM à partir de"><NumberField label="Reprendre de la mémoire aux VM à partir de" value={startup.memoryTarget} set={target => edit({ memoryTarget: target ?? 80 })} unit="%" max={100} canBeEmpty={false} /></AnswerRow>
      </div>
      {canBeWoken ? wake : <Advanced>{wake}</Advanced>}
    </Sheet>
  );
}
