import { AppWindow, type LucideIcon, Shield, SquareTerminal } from "lucide-react";
import { useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { AnswerRow, Titled } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { StateText } from "../../design/parts.tsx";
import { type Guess, guess, writeRange } from "../../firewall/address.ts";
import { isClosed, passageOf, summaryOf } from "../../firewall/rules.ts";
import { ChoiceLines } from "../../machines/hardware/Choices.tsx";
import { wall } from "../../proxmox/firewall.ts";
import { machineIcon } from "../../words/machines.ts";
import { useHost } from "../host.ts";
import type { ServerFirewallDesk } from "./desk.ts";
import { advisedOpening, arrivalAt, type Door, doors, type HostWall, isSameOpening, lets, type Opening, openingsFor, raised, rulesOf, trustedNetwork } from "./wall.ts";

const doorWords: Record<Door, { title: string; icon: LucideIcon }> = { pages: { title: "Proxmox et Trame", icon: AppWindow }, shell: { title: "SSH", icon: SquareTerminal } };
function openingWords(opening: Opening, own: HostWall): { title: string; detail?: string } {
  const near = trustedNetwork(own);
  switch (opening.is) {
    case "asWritten": return { title: rulesOf(own).length ? "Le réseau local et ceux des règles" : "Le réseau local", ...(near ? { detail: writeRange(near) } : {}) };
    case "tailscale": return { title: "Le réseau local et mes appareils Tailscale", detail: writeRange(opening.range) };
    case "thisComputer": return { title: "Le réseau local et cet ordinateur", detail: writeRange(opening.range) };
    case "everybody": return { title: "Tout le monde" };
  }
}
/** Of a door. What cannot be told from here is tried for a minute, when there is one. */
const guessWords = (answer: Guess, isTried: boolean) => (answer === guess.yes ? { text: "Ouvert", tint: "var(--good)" } : answer === guess.no ? { text: "Fermé", tint: "var(--danger)" } : { text: isTried ? "Vérifié à l’allumage" : "Pas sûr", tint: "var(--warning)" });

/** Asked before the firewall of the whole server goes up: who will still get in, and which machines begin to be filtered. */
export function RaiseSheet({ desk, close }: { desk: ServerFirewallDesk; close: () => void }) {
  const { node } = useHost(), { guests } = desk.around.get(), [filtersHosts, setFilters] = useState(desk.own.firewall.options.get(wall.isHostFiltered)), [chosen, choose] = useState<Opening>();
  const now = desk.wall(), planned: HostWall = { ...now, own: { ...now.own, options: now.own.options.with(wall.isHostFiltered, filtersHosts) } }, { doorstep } = desk, offered = openingsFor(planned, doorstep);
  // The one chosen beforehand, as long as it is good.
  const opening = chosen ?? advisedOpening(planned, doorstep), next = raised(planned, opening), filtered = guests.filter(({ isFiltered }) => isFiltered);
  return (
    <Sheet icon={Shield} title="Allumer le pare-feu" confirmation="Allumer" isReady={desk.openness(next) >= (desk.canRehearse ? guess.unsure : guess.yes)} width={560} close={close} confirm={() => void desk.raise(opening, filtersHosts)}>
      <div style={{ display: "flex" }}><Segments label="Ce qui sera filtré" choices={[{ value: "all", title: "Le serveur et ses machines" }, { value: "machines", title: "Ses machines seulement" }]} value={filtersHosts ? "all" : "machines"} choose={value => setFilters(value === "all")} /></div>
      {filtersHosts && <Titled title={`Qui pourra encore entrer dans ${node}`}><ChoiceLines label="Qui pourra encore entrer" lines={offered.map(own => ({ value: own.is, ...openingWords(own, planned) }))} value={offered.find(own => isSameOpening(own, opening))?.is ?? ""} set={is => choose(offered.find(own => own.is === is))} /></Titled>}
      <Titled title={["Depuis cet ordinateur", doorstep.visitor && writeRange(doorstep.visitor)].filter(Boolean).join("\u2003")}>
        <div>
          {(Object.keys(doors) as Door[]).map(door => (
            <AnswerRow key={door} icon={doorWords[door].icon} title={doorWords[door].title}>
              <span style={{ marginLeft: "auto", display: "flex", gap: 12, color: "var(--secondary)" }}>{`Port ${doors[door]}`}<StateText {...guessWords(lets(next, arrivalAt(doorstep, door)), desk.canRehearse)} /></span>
            </AnswerRow>
          ))}
        </div>
      </Titled>
      {filtered.length > 0 && (
        <Titled title={filtered.length === 1 ? "Machine qui sera filtrée" : "Machines qui seront filtrées"}>
          <div>{filtered.map(({ machine, firewall }) => <AnswerRow key={machine.id} icon={machineIcon(machine)} title={machine.name}><StateText {...(isClosed(firewall) ? { text: "Plus rien n’entrera", tint: "var(--warning)" } : { text: summaryOf(passageOf("in", firewall), 4), tint: "var(--good)" })} /></AnswerRow>)}</div>
        </Titled>
      )}
    </Sheet>
  );
}
