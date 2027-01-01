import { Check, Flag, Pin, Plus, X } from "lucide-react";
import { type CSSProperties, useRef, useState } from "react";
import { Button, Segments } from "../../design/buttons.tsx";
import { Advanced, type Card, ChoiceCards, IconButton, NumberField, Picker, Switch, TextField } from "../../design/controls.tsx";
import { Anchored, NativeMenu, Popover } from "../../design/overlays.tsx";
import { Block } from "../../design/parts.tsx";
import { loadOf } from "../../proxmox/cluster.ts";
import type { Setting } from "../../proxmox/configuration/configuration.ts";
import { settings, virtual } from "../../proxmox/configuration/settings.ts";
import { useMachine } from "../context.ts";
import { configurationOf, valueOf } from "../file.ts";
import { FoundArea, MarkOf, OptionGrid, OptionRow, useWanted } from "../marks.tsx";
import type { AnyOption } from "../option.ts";
import { NumberRow, SwitchRow, TextRow, useSetting, useVersion } from "../rows.tsx";
import { processor } from "./entries.ts";
import styles from "./hardware.module.css";
import { ProcessorPicture } from "./pictures.tsx";
import { familyNames, groupedModels, processorFlags, readThreads, splitsOf, threadsFlaw, totalIn, withSockets, withTotal, writeThreads } from "./processor.ts";
import { ShareEditor } from "./ShareEditor.tsx";
import { supplyOf } from "./share.ts";

/** What a machine gets of its host's processor. */
export function ProcessorBlock() {
  const { file, state, known, cluster, machine } = useMachine(), configuration = configurationOf(state), isVirtual = machine.kind === "virtualMachine", host = known.hosts[machine.node]?.processor.name, running = loadOf(machine) ? valueOf(state.setup)?.current : undefined;
  const supply = supplyOf({ is: "threads", by: isVirtual ? configuration.get(virtual.sockets) : 1 }, machine, cluster), every = supply.total ?? machine.limits.cores, cores = configuration.get(settings.cores);
  return (
    <Block title="Processeur" actions={<span className={styles.aside}>{host ?? machine.node}</span>}>
      <div className={styles.column}>
        {isVirtual ? (
          <>
            <ShareEditor option={processor.cores} supply={supply} color="var(--processor)" portion={{ amount: totalIn(configuration), held: running ? totalIn(running) : 0 }} set={({ amount }) => file.edit(configuration => withTotal(configuration, amount))} />
            <Options threads={supply.total} />
          </>
        ) : (
          <>
            <ShareEditor
              option={processor.cores} options={[processor.cores, processor.everyCore]} supply={supply} color="var(--processor)" portion={{ amount: cores ?? every, held: running ? (running.get(settings.cores) ?? every) : 0 }} set={({ amount }) => file.set(settings.cores, amount)}
              // Without a number, a container has every core of its host, however many that makes.
              aside={<>ou tous ceux de l’hôte <Switch label={processor.everyCore.title} isOn={cores === null} set={isOn => file.set(settings.cores, isOn ? null : every)} /></>}
            />
            <OptionGrid><TimeRows /></OptionGrid>
          </>
        )}
      </div>
    </Block>
  );
}

/** How much of the processor's time a machine may take, whatever kind it is. */
function TimeRows() {
  const [limit, setLimit] = useSetting(settings.processorLimit);
  return (
    <>
      {/* Proxmox writes 0 for no limit. */}
      <OptionRow option={processor.limit} help={"Jamais plus de temps de calcul que ce nombre de cœurs. Dans Proxmox\u00A0: cpulimit."}>
        <NumberField label={processor.limit.title} value={limit} set={typed => setLimit(typed === 0 ? null : typed)} isWhole={false} max={128} unit={(limit ?? 2) < 2 ? "cœur" : "cœurs"} placeholder="Aucune" width={130} />
      </OptionRow>
      <NumberRow option={processor.weight} min={1} max={10_000} placeholder="100" width={130} help={"Sa part quand toutes les machines calculent en même temps. Dans Proxmox\u00A0: cpuunits, 100 d’ordinaire."} />
    </>
  );
}

const usualModels = [
  { value: "host", title: "Celui de l’hôte", level: 4, help: "Le plus rapide. Ne migre à chaud que vers un hôte au même processeur." },
  { value: "x86-64-v3", title: "Récent", level: 3, help: "Tourne sur tout hôte Intel depuis 2013 (Haswell), AMD depuis 2017 (EPYC, Ryzen)." },
  { value: "x86-64-v2-AES", title: "Compatible", level: 2, help: "Tourne sur tout hôte Intel depuis 2010 (Westmere), AMD depuis 2011." },
];

/** Which processor a virtual machine believes it has, and how it is wired to the real one. @param threads how many the host has, when it says so */
function Options({ threads }: { threads: number | undefined }) {
  const { file, state, known, machine } = useMachine(), configuration = configurationOf(state), get = <Value,>(setting: Setting<Value>) => configuration.get(setting), total = totalIn(configuration), sockets = get(virtual.sockets);
  const used: [AnyOption, boolean][] = [
    [processor.sockets, sockets > 1], [processor.limit, get(settings.processorLimit) !== null], [processor.weight, get(settings.processorWeight) !== null], [processor.plugged, get(virtual.pluggedProcessors) !== null], [processor.numa, get(virtual.hasNUMA)],
    [processor.hidden, get(virtual.hidesHypervisor)], [processor.vendor, !!get(processor.vendor.setting)], [processor.addressing, !!get(processor.addressing.setting)], [processor.affinity, !!get(virtual.processorAffinity)], [processor.flags, get(virtual.processorFlags).length > 0],
  ];
  return (
    <>
      <FoundArea options={[processor.model]}>
        <div className={styles.column} style={{ gap: 10 }}>
          <div style={{ display: "flex", gap: 10, alignItems: "center", fontWeight: 500 }}>{processor.model.title}<MarkOf of={processor.model} /></div>
          <ModelCards models={known.offers[machine.node]?.processorModels ?? []} />
        </div>
      </FoundArea>
      <Advanced used={used.flatMap(([{ title }, isUsed]) => (isUsed ? [title] : []))} isWanted={useWanted(used.map(([option]) => option))}>
        <OptionGrid>
          <OptionRow option={processor.sockets} help="Utile aux systèmes dont la licence compte les sockets.">
            <Picker label={processor.sockets.title} value={String(sockets)} set={wanted => file.edit(configuration => withSockets(configuration, Number(wanted)))} width={130} choices={splitsOf(total).map(count => ({ value: String(count), title: `${count} × ${total / count} ${total / count < 2 ? "cœur" : "cœurs"}` }))} />
          </OptionRow>
          <TimeRows />
          <OptionRow option={processor.plugged} help={"Les autres pourront être branchés pendant que la machine tourne. Dans Proxmox\u00A0: vcpus."}>
            <NumberField label={processor.plugged.title} value={get(virtual.pluggedProcessors)} set={typed => file.set(virtual.pluggedProcessors, typed === total ? null : typed)} min={1} max={total} placeholder="Tous" width={130} />
          </OptionRow>
          <OptionRow option={processor.numa} help="Montre à la machine quelle mémoire est proche de quel processeur. Nécessaire aux grandes pages et à l’ajout à chaud.">
            <Switch label={processor.numa.title} isOn={get(virtual.hasNUMA)} set={isOn => file.set(virtual.hasNUMA, isOn)} disabled={!!get(virtual.hugePages)} />
          </OptionRow>
          <SwitchRow option={processor.hidden} help="Le système ne voit pas qu’il est dans une machine virtuelle. Certains pilotes Nvidia l’exigent." />
          <TextRow option={processor.vendor} placeholder="Par défaut" width={130} help="Le nom que Windows voit à la place de l’hyperviseur. Certains pilotes en attendent un précis." />
          <OptionRow option={processor.addressing} help={"Limite la mémoire que la machine peut adresser. Dans Proxmox\u00A0: phys-bits."}>
            <Picker label={processor.addressing.title} value={get(processor.addressing.setting)} set={size => file.set(processor.addressing.setting, size)} width={130} choices={[{ value: "", title: "Selon le type" }, { value: "host", title: "De l’hôte" }, ...[36, 39, 40, 42, 46, 48, 52].map(size => ({ value: String(size), title: `${size}\u00A0bits` }))]} />
          </OptionRow>
        </OptionGrid>
        <AffinityEditor threads={threads} />
        <FlagsEditor />
      </Advanced>
    </>
  );
}

/** The three types that suit almost everybody, and the way to all the others. @param models everything the host can imitate */
function ModelCards({ models }: { models: string[] }) {
  const [model, set] = useSetting(virtual.processorModel), [isListing, setListing] = useState(false), [search, setSearch] = useState("");
  // All of them until the host has said what it knows.
  const usual = usualModels.filter(({ value }) => !models.length || models.includes(value)), isUsual = usual.some(({ value }) => value === model);
  const cards: Card[] = [...usual.map(({ level, ...card }) => ({ ...card, detail: card.value, picture: <ProcessorPicture level={level} /> })), { value: "other", title: "Autre modèle", detail: isUsual ? "Intel, AMD, kvm64" : model, picture: <ProcessorPicture /> }];
  const choose = (name: string) => {
    set(name);
    setListing(false);
  };
  return (
    <Anchored>
      {(anchor, hook) => (
        <div style={hook}>
          <ChoiceCards label={processor.model.title} narrowest={150} cards={cards} value={isUsual ? model : "other"} set={value => (value === "other" ? setListing(true) : set(value))} />
          <Popover anchor={anchor} isOpen={isListing} close={() => setListing(false)}>
            <div className={styles.models}>
              <TextField label="Rechercher un modèle" placeholder="Rechercher" value={search} set={setSearch} autoFocus />
              <div>
                {groupedModels(models.filter(name => name.toLowerCase().includes(search.toLowerCase()))).map(({ family, models }) => [
                  <h3 key={family}>{familyNames[family]}</h3>,
                  ...models.map(({ name, year }) => <button key={name} type="button" onClick={() => choose(name)}>{name}{name === model && <Check size={13} strokeWidth={2.6} aria-hidden />}<span>{year}</span></button>),
                ])}
              </div>
            </div>
          </Popover>
        </div>
      )}
    </Anchored>
  );
}

/** The threads of the host a machine may run on: pressed one by one, swept over, or typed as Proxmox writes them. */
function AffinityEditor({ threads }: { threads: number | undefined }) {
  const [written, set] = useSetting(virtual.processorAffinity), [typed, setTyped] = useState<string>(), sweep = useRef<boolean>(undefined), text = typed ?? written, flaw = threadsFlaw(text, threads), chosen = readThreads(written) ?? new Set<number>();
  const type = (text: string) => {
    setTyped(text);
    if (!threadsFlaw(text, threads)) set(writeThreads(readThreads(text)!));
  };
  const turn = (thread: number, isIn: boolean) => set(writeThreads(isIn ? [...chosen, thread] : [...chosen].filter(other => other !== thread)));
  return (
    <div>
      <OptionRow option={{ ...processor.affinity, icon: Pin }}><TextField label={processor.affinity.title} value={text} set={type} onBlur={() => setTyped(undefined)} placeholder="Tous les threads" isRefused={!!flaw} title={flaw} style={{ width: 172 } as CSSProperties} /></OptionRow>
      {threads !== undefined && (
        <div className={styles.threads} onPointerUp={() => { sweep.current = undefined; }} onPointerLeave={() => { sweep.current = undefined; }}>
          {Array.from({ length: threads }, (_, thread) => (
            <button
              key={thread} type="button" aria-label={`Thread ${thread}`} aria-pressed={chosen.has(thread)}
              // What the sweep in progress does: it adds, or it takes away.
              onPointerDown={event => { event.currentTarget.releasePointerCapture(event.pointerId); sweep.current = !chosen.has(thread); turn(thread, sweep.current); }}
              onPointerEnter={() => sweep.current !== undefined && chosen.has(thread) !== sweep.current && turn(thread, sweep.current)}
              onKeyDown={event => { if (event.key === " " || event.key === "Enter") { event.preventDefault(); turn(thread, !chosen.has(thread)); } }}
            >
              {thread}
            </button>
          ))}
        </div>
      )}
    </div>
  );
}

const groupTitles = { speed: "Performances", intel: "Correctifs Intel", amd: "Correctifs AMD" };

/** The flags a machine forces on its processor, whatever its type says. Most have none. */
function FlagsEditor() {
  const [list, set] = useSetting(virtual.processorFlags), { known, machine } = useMachine(), isAtLeast = useVersion();
  // `+aes`, `-pcid`, in the order they were written, those nobody here knows included.
  const forced = list.map(text => ({ name: text.replace(/^[+-]/, ""), isOn: !text.startsWith("-") })), force = (name: string, isOn: boolean | undefined) => {
    const others = forced.filter(flag => flag.name !== name), next = isOn === undefined ? others : forced.some(flag => flag.name === name) ? forced.map(flag => (flag.name === name ? { name, isOn } : flag)) : [...forced, { name, isOn }];
    set(next.map(({ name, isOn }) => `${isOn ? "+" : "-"}${name}`));
  };
  // Those that make sense on this host first.
  const order = known.hosts[machine.node]?.processor.name.includes("AMD") ? (["speed", "amd", "intel"] as const) : (["speed", "intel", "amd"] as const);
  const offered = order.map(group => processorFlags.filter(flag => flag.group === group && !forced.some(({ name }) => name === flag.name) && (!flag.since || isAtLeast(flag.since))));
  return (
    <div>
      <OptionRow option={{ ...processor.flags, icon: Flag }}>
        <span style={{ anchorName: "--flags" } as CSSProperties}><Button icon={Plus} popoverTarget="flags" disabled={!offered.some(({ length }) => length)}>Ajouter</Button></span>
        <NativeMenu id="flags" anchor="--flags" families={offered.map(flags => flags.map(({ name, title, group }) => ({ title: group === "speed" ? `${title} (${name})` : `${title}, ${groupTitles[group].split(" ")[1]} (${name})`, choose: () => force(name, true) })))} />
      </OptionRow>
      {forced.map(({ name, isOn }) => {
        const known = processorFlags.find(flag => flag.name === name);
        return (
          <div key={name} className={styles.flag} title={known?.help}>
            <b>{known?.title ?? name}</b>
            {known && <code>{name}</code>}
            <Segments label={known?.title ?? name} choices={[{ value: "on", title: "Activé" }, { value: "off", title: "Désactivé" }]} value={isOn ? "on" : "off"} choose={choice => force(name, choice === "on")} />
            <IconButton icon={X} label="Ne plus forcer" isFilled={false} onClick={() => force(name, undefined)} />
          </div>
        );
      })}
    </div>
  );
}
