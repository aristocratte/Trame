import { X } from "lucide-react";
import { useEffect } from "react";
import { Button } from "../design/buttons.tsx";
import { FloatingBar } from "../design/overlays.tsx";
import { IconTile, PageHeader } from "../design/parts.tsx";
import { MachineContext, type OnMachine } from "../machines/context.ts";
import { HardwarePage } from "../machines/hardware/HardwarePage.tsx";
import { sayMemory } from "../machines/hardware/memory.ts";
import { Spotlight } from "../machines/marks.tsx";
import { OptionsPage } from "../machines/options/OptionsPage.tsx";
import { useSpotlight } from "../machines/spotlight.ts";
import { nextNumber } from "../proxmox/calls.ts";
import { type Cluster, diskStorages, free, roomiest } from "../proxmox/cluster.ts";
import { cardSettings, cardsOf } from "../proxmox/configuration/cards.ts";
import { settings } from "../proxmox/configuration/settings.ts";
import { attempt } from "../servers/link.ts";
import type { Known, Session } from "../servers/session.ts";
import { Page } from "../shell/Page.tsx";
import type { Subject } from "../shell/place.ts";
import { useStore } from "../store.ts";
import { machineIcon, reference } from "../words/machines.ts";
import { type Draft, keysOfLastTime, type Lack, shortestPassword, threadsIn } from "./draft.ts";
import { type DraftPlace, Essentials } from "./Essentials.tsx";
import styles from "./newMachine.module.css";
import { titleOf } from "./systems/known.ts";
import { offerOf } from "./systems/offers.ts";
import { mainDiskIn, withMainDiskOn } from "./tiles.tsx";

type Props = { session: Session; known: Known; cluster: Cluster; subject: Extract<Subject, { is: "newMachine" }>; open: (subject: Subject) => void };

/** A machine that is not there yet, set up on pages like those of the others. */
export function NewMachinePage({ session, known, cluster, subject, open }: Props) {
  const { draft, aside } = useStore(session.workshop.state), { file } = draft, { number, node } = useStore(draft.state), state = useStore(file.state), { machine, source } = draft, { tab } = subject, lack = draft.lack(cluster.machines), target: OnMachine = { session, known, cluster, machine, file, state, open };
  useEffect(() => void fillIn(draft, session, cluster), [draft]);
  useEffect(() => settle(draft, cluster, known), [node]);
  const isNumbered = /^\d+$/.test(number);
  const show = (place: DraftPlace) => {
    open({ is: "newMachine", tab: "summary" });
    // The section has to be there to be shown.
    setTimeout(() => {
      const box = document.querySelector<HTMLElement>(`[data-place="${place}"]`);
      box?.scrollIntoView({ block: "center", behavior: "smooth" });
      const field = box?.querySelector<HTMLElement>("input:not([type=range])");
      // A field has a ring of its own.
      if (field && place !== "disk") field.focus();
      else box?.animate([{ outline: "2px solid var(--accent)", outlineOffset: "2px", borderRadius: "16px" }, { outline: "2px solid transparent", outlineOffset: "2px", borderRadius: "16px" }], { duration: 1_800, easing: "ease-in" });
    }, tab === "summary" ? 0 : 120);
  };
  const create = () => {
    // Something is half typed, or has been refused.
    const unfinished = document.querySelector<HTMLElement>('main [aria-invalid="true"], main [data-unfinished="true"] input');
    if (unfinished) return unfinished.focus();
    if (machine.kind === "container") keysOfLastTime.keep(draft.state.get().keys);
    void session.workshop.makeDraft();
  };
  return (
    <MachineContext value={target}>
      <Spotlight value={useSpotlight(subject)}>
        <Page part={tab} header={<PageHeader tile={<IconTile icon={machineIcon(machine)} side={42} />} title={machine.name} facts={[isNumbered ? reference(machine) : machine.kind === "container" ? "Conteneur" : "Machine virtuelle", source && titleOf(offerOf(source).system)]} />}>
          {aside.length > 0 && tab === "summary" && <div className={styles.asides}>{aside.map((other, index) => <span key={index} style={{ display: "inline-flex" }}><Button onClick={() => session.workshop.bringForward(other)}>{`Reprendre ${other.name || "l’autre machine"}`}</Button><Button weight="quiet" icon={X} aria-label="Abandonner" title="Abandonner" onClick={() => session.workshop.drop(other)} /></span>)}</div>}
          {tab === "hardware" ? <HardwarePage /> : tab === "options" ? <OptionsPage /> : <Essentials key={aside.length} draft={draft} />}
        </Page>
        {/* What is still lacking, or what is about to be made. It goes along with the three sections. */}
        <FloatingBar>
          <div className={styles.bar}>{lack ? <button type="button" className={styles.lack} onClick={() => show(placeOf(lack))}>{wordsFor(lack)}</button> : <><b>{draft.name}</b><span>{shareOf(draft)}</span></>}</div>
          <Button weight="primary" disabled={!!lack} onClick={create}>Créer</Button>
        </FloatingBar>
      </Spotlight>
    </MachineContext>
  );
}

const placeOf = ({ is }: Lack): DraftPlace => (is === "longerPassword" || is === "access" ? "password" : is);
function wordsFor(lack: Lack): string {
  switch (lack.is) {
    case "system": return "Il manque un système";
    case "name": return "Il manque un nom";
    case "number": return `Numéro\u00A0: ${lack.flaw.charAt(0).toLowerCase()}${lack.flaw.slice(1)}`;
    case "disk": return "Il manque un disque";
    case "longerPassword": return `Mot de passe\u00A0: ${shortestPassword} caractères au moins`;
    case "access": return "Il manque un mot de passe ou une clé";
  }
}
/** `2 cœurs`, `1 Go`, `8 Go sur local-lvm`: what it will take. */
function shareOf({ file: { configuration }, state }: Draft): string {
  const { kind } = state.get(), threads = threadsIn(configuration, kind), disk = mainDiskIn(configuration, kind);
  return [threads ? `${threads}\u00A0${threads > 1 ? "cœurs" : "cœur"}` : "Tous les cœurs", sayMemory(configuration.get(settings.memory)), disk && (disk.isCopy ? `Disque sur ${disk.storage}` : `${disk.size}\u00A0Go sur ${disk.storage}`)].filter(Boolean).join("   ");
}

/** Fills in what nobody has said yet: the host with the most memory left, the first number that is free, the keys of last time. */
async function fillIn(draft: Draft, session: Session, cluster: Cluster): Promise<void> {
  const memory = (id: string) => { const load = cluster.nodes.find(node => node.id === id)?.load; return load ? free(load.memory) : 0; };
  // Without a host, nobody has seen this one yet.
  if (!draft.state.get().node) draft.learn({ node: cluster.nodes.map(({ id }) => id).sort((a, b) => memory(b) - memory(a))[0] ?? "", keys: keysOfLastTime.get() });
  const { number: typed } = draft.state.get(), isTaken = (number: number) => cluster.machines.some(({ id }) => id === number);
  // One that somebody else has taken since is of no use.
  if (typed && !isTaken(Number(typed))) return;
  const answer = await attempt(() => nextNumber(session.link));
  // Somebody may have typed one in the meantime.
  if (draft.state.get().number !== typed) return;
  let first = 100;
  while (isTaken(first) || session.workshop.making(first)) first += 1;
  draft.learn({ number: "value" in answer && !session.workshop.making(Number(answer.value)) ? answer.value : String(first) });
}
/** After another host has been chosen: what the first one alone had is looked for on this one. */
function settle(draft: Draft, cluster: Cluster, known: Known): void {
  const { kind, node } = draft.state.get(), storages = diskStorages(cluster, { node, kind }), best = roomiest(storages)?.name, bridges = known.offers[node]?.bridges, { file } = draft;
  const disk = mainDiskIn(file.configuration, kind);
  if (disk && best && !storages.some(({ name }) => name === disk.storage)) file.edit(configuration => withMainDiskOn(configuration, best, kind));
  const [first] = bridges ?? [];
  if (first) for (const { slot, bridge } of cardsOf(file.configuration, kind)) if (!bridges?.some(({ name }) => name === bridge)) file.set(cardSettings.bridge(slot), first.name);
}
