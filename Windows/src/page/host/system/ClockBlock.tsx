import { AlarmClock, Clock, Globe } from "lucide-react";
import { useEffect, useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { TextField } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { Fact, StateText } from "../../design/parts.tsx";
import { ChoiceLines } from "../../machines/hardware/Choices.tsx";
import { type HostClock, readingClock, setZone } from "../../proxmox/hostClock.ts";
import { DeskBlock, useBlock } from "./block.tsx";
import styles from "./system.module.css";
import { cityOf, clockDifference, clockTint, offsetOf, ownZone, zonesMatching } from "./words.ts";

/** The time as a host has it, against that of this computer. */
export function ClockBlock() {
  const desk = useBlock(readingClock), [isChoosing, setChoosing] = useState(false);
  return (
    <>
      <DeskBlock title="Horloge" desk={desk} actions={() => <Button onClick={() => setChoosing(true)}>Changer de fuseau</Button>}>
        {clock => (
          <dl className={styles.facts}>
            <Fact icon={Clock} title="Heure"><Ticking clock={clock} /></Fact>
            <Fact icon={Globe} title="Fuseau">{`${cityOf(clock.zone)}\u2003${offsetOf(clock.zone)}`}</Fact>
            <Fact icon={AlarmClock} title="Écart" help="Avec l’heure de cet ordinateur"><StateText text={clockDifference(clock)} tint={clockTint(clock)} /></Fact>
          </dl>
        )}
      </DeskBlock>
      {isChoosing && <ZoneSheet current={desk.value?.zone ?? ""} close={() => setChoosing(false)} choose={zone => void desk.send((link, node) => setZone(link, node, zone))} />}
    </>
  );
}
function Ticking({ clock: { zone, lead } }: { clock: HostClock }) {
  const [now, setNow] = useState(Date.now);
  useEffect(() => {
    const timer = setInterval(() => setNow(Date.now()), 1_000);
    return () => clearInterval(timer);
  }, []);
  return <span style={{ fontVariantNumeric: "tabular-nums" }}>{new Date(now + lead * 1000).toLocaleTimeString("fr-FR", { timeZone: zone })}</span>;
}
function ZoneSheet({ current, close, choose }: { current: string; close: () => void; choose: (zone: string) => void }) {
  const [text, setText] = useState(""), [zone, set] = useState(current), own = ownZone();
  return (
    <Sheet icon={Globe} title="Fuseau horaire" confirmation="Changer" isReady={zone !== current} width={480} close={close} confirm={() => choose(zone)}>
      <TextField label="Chercher une ville" value={text} set={setText} placeholder="Paris, Toronto, Tahiti" />
      <ChoiceLines label="Fuseau" value={zone} set={set} lines={zonesMatching(text, [zone, current]).slice(0, 5).map(zone => ({ value: zone, title: cityOf(zone), detail: `${zone === own ? "Celui de cet ordinateur\u2003" : ""}${offsetOf(zone)}` }))} />
    </Sheet>
  );
}
