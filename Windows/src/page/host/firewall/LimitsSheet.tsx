import { Gauge, Hourglass, List, type LucideIcon, ScrollText, Timer, Waypoints, Zap } from "lucide-react";
import { useState } from "react";
import { AnswerRow, NumberField, Picker, Switch, Titled, Toggles } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import type { FirewallDesk } from "../../firewall/desk.ts";
import type { Setting } from "../../proxmox/configuration/configuration.ts";
import { type LogLimit, optionsChange, wall } from "../../proxmox/firewall.ts";

/** Protocols that open a second connection by themselves, as Proxmox names them. */
const helpers = ["amanda", "ftp", "irc", "netbios-ns", "pptp", "sane", "sip", "snmp", "tftp"].map(name => ({ value: name, title: name }));
const units: { value: LogLimit["unit"]; title: string }[] = [{ value: "second", title: "par seconde" }, { value: "minute", title: "par minute" }, { value: "hour", title: "par heure" }, { value: "day", title: "par jour" }];

const beside = { display: "flex", alignItems: "center", gap: 10, color: "var(--secondary)" };

/** Numbers that only make sense once they are typed whole: nothing is sent before the sheet is confirmed. */
export function LimitsSheet({ whole, own, close }: { whole: FirewallDesk; own: FirewallDesk; close: () => void }) {
  const before = own.firewall.options, [host, setHost] = useState(before), [limit, setLimit] = useState(whole.firewall.options.get(wall.logLimit)), change = optionsChange(before, host), { values, removals } = change.is === "options" ? change.change : { values: {}, removals: [] };
  const isHostChanged = Object.keys(values).length + removals.length > 0, isLimitChanged = JSON.stringify(limit) !== JSON.stringify(whole.firewall.options.get(wall.logLimit));
  const number = (title: string, icon: LucideIcon, setting: Setting<number | null>, usual: number, min: number, max: number, unit?: string) => (
    <AnswerRow icon={icon} title={title}>
      <span style={beside}>{unit}<NumberField label={title} value={host.get(setting)} set={value => setHost(host.with(setting, value))} min={min} max={max} placeholder={usual.toLocaleString("fr-FR")} width={130} /></span>
    </AnswerRow>
  );
  return (
    <Sheet icon={Gauge} title="Limites et protocoles" confirmation="Enregistrer" isReady={isHostChanged || isLimitChanged} width={620} close={close} confirm={() => { if (isHostChanged) own.ask([change]); if (isLimitChanged) whole.set(wall.logLimit, limit); }}>
      <Titled title="Connexions suivies">
        <div>
          {number("Au plus", Waypoints, wall.mostConnections, 262_144, 32_768, 4_194_304)}
          {number("Oubliées après un silence de", Hourglass, wall.idleConnectionLife, 432_000, 7875, 2_678_400, "secondes")}
          {number("Oubliées à moitié ouvertes après", Timer, wall.halfOpenConnectionLife, 60, 30, 60, "secondes")}
        </div>
      </Titled>
      {host.get(wall.resistsFloods) && <Titled title="Nouvelles connexions d’une même adresse"><div>{number("Par seconde", Gauge, wall.floodRate, 200, 1, 100_000)}{number("D’un coup", Zap, wall.floodBurst, 1000, 1, 100_000)}</div></Titled>}
      <Titled title="Protocoles à deux connexions"><Toggles label="Protocoles à deux connexions" choices={helpers} values={host.get(wall.connectionHelpers).split(",").filter(Boolean)} set={names => setHost(host.with(wall.connectionHelpers, names.toSorted().join(",")))} /></Titled>
      <Titled title="Journal">
        <div>
          <AnswerRow icon={ScrollText} title="Le limiter"><Switch label="Limiter le journal" isOn={limit.isOn} set={isOn => setLimit({ ...limit, isOn })} /></AnswerRow>
          {limit.isOn && (
            <>
              <AnswerRow icon={List} title="Lignes">
                <span style={beside}>
                  <NumberField label="Lignes" value={limit.lines} set={lines => setLimit({ ...limit, lines: lines ?? 1 })} min={1} max={100_000} width={90} />
                  <Picker label="Par" value={limit.unit} set={unit => setLimit({ ...limit, unit })} choices={units} width={130} />
                </span>
              </AnswerRow>
              <AnswerRow icon={Zap} title="Avant de compter"><NumberField label="Avant de compter" value={limit.burst} set={burst => setLimit({ ...limit, burst: burst ?? 0 })} min={0} max={100_000} width={90} /></AnswerRow>
            </>
          )}
        </div>
      </Titled>
    </Sheet>
  );
}
