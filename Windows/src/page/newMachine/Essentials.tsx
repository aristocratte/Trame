import { Cable, ChevronDown, Key, Play, Plus, SquareTerminal, Tag } from "lucide-react";
import { type ReactNode, useState } from "react";
import { Button } from "../design/buttons.tsx";
import { CheckedField, NumberField, Picker, Switch, TextField, Titled } from "../design/controls.tsx";
import { amount } from "../design/format.ts";
import { Anchored, Popover } from "../design/overlays.tsx";
import { Block } from "../design/parts.tsx";
import { useMachine } from "../machines/context.ts";
import { configurationOf } from "../machines/file.ts";
import { newCard } from "../machines/hardware/cards.ts";
import { plug } from "../machines/hardware/part.ts";
import { OptionRow } from "../machines/marks.tsx";
import { numberFlaw } from "../machines/naming.ts";
import { option } from "../machines/option.ts";
import { AddressRow } from "../machines/options/CloudInitBlock.tsx";
import { addressOf, startup } from "../machines/options/entries.ts";
import { KeyList } from "../machines/options/KeyList.tsx";
import { keyLines, readKey } from "../machines/options/keys.ts";
import { SwitchRow, useSetting } from "../machines/rows.tsx";
import { free } from "../proxmox/cluster.ts";
import { cardSettings, cardsOf } from "../proxmox/configuration/cards.ts";
import type { Setting } from "../proxmox/configuration/configuration.ts";
import { container, settings } from "../proxmox/configuration/settings.ts";
import { useStore } from "../store.ts";
import { type Draft, newNameFlaw, shortestPassword, tidyName } from "./draft.ts";
import styles from "./newMachine.module.css";
import { SystemBlock } from "./systems/SystemBlock.tsx";
import { DiskTile, MemoryTile, ProcessorTile } from "./tiles.tsx";

/** Where a new machine is told what it still needs. */
export type DraftPlace = "system" | "name" | "number" | "password" | "disk";
const Place = ({ name, children }: { name: DraftPlace; children: ReactNode }) => <div data-place={name}>{children}</div>;

/** All that a new machine needs, on one page. The rest is on the same pages as for one that exists. */
export const Essentials = ({ draft }: { draft: Draft }) => (
  <>
    <Place name="system"><SystemBlock draft={draft} /></Place>
    <Identity draft={draft} />
    <div className={styles.level}>
      <div><ProcessorTile /></div>
      <div><MemoryTile /></div>
      <Place name="disk"><DiskTile /></Place>
    </div>
    <div className={`${styles.level} ${styles.halves}`}>
      <NetworkEssentials />
      <StartEssentials draft={draft} />
    </div>
  </>
);

/** What the machine is called, where it lives, and who gets into it. */
function Identity({ draft }: { draft: Draft }) {
  const { cluster } = useMachine(), { kind, node, number, password, keys } = useStore(draft.state), [name, setName] = useSetting(settings.name(kind)), hosts = cluster.nodes.filter(({ load }) => load), isContainer = kind === "container";
  /** What is typed is what is asked for, not letter for letter what the machine is called: that shows at the top of the page. */
  const [typed, setTyped] = useState<string>(), shown = typed !== undefined && (tidyName(typed) === name || newNameFlaw(typed)) ? typed : name;
  const flaw = numberFlaw(number, cluster.machines);
  const type = (text: string) => {
    setTyped(text);
    setName(newNameFlaw(text) ? "" : tidyName(text));
  };
  return (
    <div className={`${styles.identity} ${isContainer ? styles.wide : ""} ${hosts.length > 1 ? styles.hosts : ""}`}>
      <Place name="name"><Titled title="Nom"><CheckedField label="Nom" value={shown} set={type} placeholder="web" flaw={newNameFlaw(shown)} spellCheck={false} /></Titled></Place>
      <Place name="number"><Titled title="Numéro"><CheckedField label="Numéro" value={number} set={number => draft.learn({ number: number.trim() })} flaw={number ? flaw : undefined} inputMode="numeric" /></Titled></Place>
      {hosts.length > 1 && <Titled title="Hôte"><Picker label="Hôte" value={node} set={node => draft.learn({ node })} width="100%" choices={hosts.map(({ id, load }) => ({ value: id, title: `${id}\u2003${load ? amount(free(load.memory)) : ""} libres` }))} /></Titled>}
      {isContainer && (
        <>
          <Place name="password">
            <Titled title="Mot de passe root"><CheckedField label="Mot de passe root" type="password" autoComplete="new-password" value={password} set={password => draft.learn({ password })} placeholder="Aucun" flaw={password && password.length < shortestPassword ? `${shortestPassword} caractères au moins` : undefined} /></Titled>
          </Place>
          <Titled title="Clés SSH"><KeysButton keys={keys} set={keys => draft.learn({ keys })} /></Titled>
        </>
      )}
    </div>
  );
}

const sshKeys = option({ id: "ssh", option: "ssh-public-keys", read: () => "", write: configuration => configuration } satisfies Setting<string>, "Clés SSH", Key);
/** Whose keys open the container. They are read, added and taken away over the page: most people have one, and it stays the same. */
function KeysButton({ keys, set }: { keys: string; set: (keys: string) => void }) {
  const [isOpen, open] = useState(false), lines = keyLines(keys), first = lines[0] === undefined ? "Aucune" : readKey(lines[0])?.comment || "Sans nom", more = lines.length - 1, Mark = lines.length ? ChevronDown : Plus;
  return (
    <Anchored>
      {(anchor, hook) => (
        <>
          <button type="button" className={styles.keys} style={hook} onClick={() => open(true)}><span>{more > 0 ? `${first} et ${more} ${more > 1 ? "autres" : "autre"}` : first}</span><Mark size={14} strokeWidth={2.2} aria-hidden /></button>
          <Popover anchor={anchor} isOpen={isOpen} close={() => open(false)}><div style={{ width: 480, maxWidth: "none", padding: 18 }}><KeyList option={sshKeys} keys={keys} set={set} startsAdding={!keys} /></div></Popover>
        </>
      )}
    </Anchored>
  );
}

/** What the first card of a new machine is plugged into, and the address it takes there. */
function NetworkEssentials() {
  const { file, state, known, machine } = useMachine(), { kind } = machine, configuration = configurationOf(state), cards = cardsOf(configuration, kind), bridges = known.offers[machine.node]?.bridges, [card] = cards;
  const wordsFor = (name: string) => { const bridge = bridges?.find(bridge => bridge.name === name), more = bridge?.comment ?? bridge?.address; return more ? `${name}\u2003${more}` : name; };
  return (
    <Block title="Réseau" count={cards.length > 1 ? `${cards.length} cartes` : undefined} actions={!card && <Button icon={Plus} onClick={() => plug(file, newCard(kind, configuration, bridges?.map(({ name }) => name) ?? []))}>Ajouter une carte</Button>}>
      {card && (
        <div className={styles.rows}>
          <OptionRow option={option(cardSettings.bridge(card.slot), "Pont", Cable)}>
            {/* Chosen among several, named when there is only one, typed when the account may not list them. */}
            {bridges && (bridges.length > 1 || (bridges[0] && bridges[0].name !== card.bridge)) ? <Picker label="Pont" value={card.bridge} set={bridge => file.set(cardSettings.bridge(card.slot), bridge)} width={224} choices={bridges.map(({ name }) => ({ value: name, title: wordsFor(name) }))} />
              : bridges?.[0] ? <span style={{ color: "var(--secondary)" }}>{wordsFor(bridges[0].name)}</span> : <TextField label="Pont" value={card.bridge} set={bridge => file.set(cardSettings.bridge(card.slot), bridge)} placeholder="vmbr0" style={{ width: 172 }} />}
          </OptionRow>
          {kind === "container" && <AddressRow option={{ ...addressOf(card.slot), setting: cardSettings.address(card.slot, kind), title: "Adresse" }} version={4} slot={card.slot} kind={kind} neighbour={bridges?.find(({ name }) => name === card.bridge)?.address} />}
          <OptionRow option={option(cardSettings.vlan(card.slot), "VLAN", Tag)}><NumberField label="VLAN" value={card.vlan} set={vlan => file.set(cardSettings.vlan(card.slot), vlan)} min={1} max={4094} placeholder="Aucun" /></OptionRow>
        </div>
      )}
    </Block>
  );
}

const after = option({ id: "after", option: "start", read: () => true, write: configuration => configuration } satisfies Setting<boolean>, "Démarrer une fois créée", Play), withoutLogin = option(container.consoleMode, "Console sans identifiants", SquareTerminal);
/** What happens once the machine is made, and each time its server starts. */
function StartEssentials({ draft }: { draft: Draft }) {
  const { kind, startsAfter } = useStore(draft.state), [mode, setMode] = useSetting(container.consoleMode);
  return (
    <Block title="Démarrage">
      <div className={styles.rows}>
        <OptionRow option={after}><Switch label={after.title} isOn={startsAfter} set={startsAfter => draft.learn({ startsAfter })} /></OptionRow>
        <SwitchRow option={startup.start} />
        {kind === "container" && <OptionRow option={withoutLogin} help="Qui peut ouvrir la console y est alors root."><Switch label={withoutLogin.title} isOn={mode === "shell"} set={isOpen => setMode(isOpen ? "shell" : "tty")} /></OptionRow>}
      </div>
    </Block>
  );
}
