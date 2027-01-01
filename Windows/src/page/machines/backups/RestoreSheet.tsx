import { Archive, ArrowRight, Check, Cpu, LayoutGrid, type LucideIcon, MemoryStick, Network, Play, Power, ShieldOff, TriangleAlert, Zap } from "lucide-react";
import { useEffect, useState } from "react";
import { Button, Segments } from "../../design/buttons.tsx";
import { Advanced, AnswerRow, CheckedField, ChoiceCards, NumberField, Switch, TextField, Titled } from "../../design/controls.tsx";
import { amount, coarse, number as written, precise } from "../../design/format.ts";
import { Sheet } from "../../design/overlays.tsx";
import { Explanation, IconTile } from "../../design/parts.tsx";
import { heldConfiguration, nextNumber } from "../../proxmox/calls.ts";
import { diskStorages, loadOf, type Machine, roomiest } from "../../proxmox/cluster.ts";
import { cardsOf } from "../../proxmox/configuration/cards.ts";
import type { Configuration } from "../../proxmox/configuration/configuration.ts";
import { carriedVolumes, disksOf, sizeOfAll, storageOf, storagesOf } from "../../proxmox/configuration/disks.ts";
import { disk, settings, virtual } from "../../proxmox/configuration/settings.ts";
import type { Pool } from "../../proxmox/pools.ts";
import { attempt } from "../../servers/link.ts";
import { CopyPlace } from "../../storages/StorageCards.tsx";
import { counted } from "../../words/french.ts";
import { machineIcon, standing } from "../../words/machines.ts";
import { BeforeAfter } from "../BeforeAfter.tsx";
import { BandwidthRow, PoolRow, usePools } from "../commands/JobFields.tsx";
import { useMachine } from "../context.ts";
import { type Backup, valueOf } from "../file.ts";
import { isShutdown, type Job, type RestoreChanges } from "../jobs.ts";
import { Obstacles } from "../MachineHeader.tsx";
import { copyName, nameFlaw, numberFlaw } from "../naming.ts";
import styles from "./backups.module.css";
import { placesOf, readHeld } from "./restore.ts";

/** Makes a machine of a backup: the one it was made from, as it was, or another one beside it. */
export function RestoreSheet({ backup: { volume, storage }, close }: { backup: Backup; close: () => void }) {
  const { session, known, cluster, machine, state, open } = useMachine(), { link } = session, pools = usePools(link), isContainer = machine.kind === "container";
  const [makesAnother, setMakesAnother] = useState(false), [typed, setTyped] = useState(""), [startsAfter, setStartsAfter] = useState(loadOf(machine) !== undefined), [changes, setChanges] = useState<RestoreChanges>({});
  const [name, setName] = useState(() => copyName(machine, cluster.machines)), [number, setNumber] = useState(""), [hasNewAddresses, setNewAddresses] = useState(true), [startsNew, setStartsNew] = useState(false);
  /** The settings in the backup, once it has been opened. Some are locked with a key nobody gave: the machine as it is then says enough. */
  const [held, setHeld] = useState<Configuration>();
  useEffect(() => {
    void attempt(() => heldConfiguration(link, { node: machine.node, name: storage.name }, volume.id)).then(answer => "value" in answer && setHeld(readHeld(answer.value)));
    void attempt(() => nextNumber(link)).then(answer => "value" in answer && setNumber(typed => typed || answer.value));
  }, [link, volume.id]);

  const current = valueOf(state.setup)?.current, set = held ?? current, disks = set ? carriedVolumes(set).filter(({ use }) => use.is !== "unused") : [], origins = storagesOf(disks), places = diskStorages(cluster, machine);
  // Where one of them was is not there any more: they have to go somewhere else.
  const areHomeless = origins.some(origin => !places.some(({ name }) => name === origin)), hasChoice = origins.length > 0 && (places.length > 1 || areHomeless), place = changes.storage ?? (areHomeless ? roomiest(places)?.name : undefined);
  const change = (news: Partial<RestoreChanges>) => setChanges({ ...changes, ...news });
  const field = (
    <Titled title="Stockage"><CopyPlace storages={places} origins={areHomeless ? [] : origins} size={sizeOfAll(disks)} value={place ?? ""} set={storage => change({ storage: storage || undefined })} /></Titled>
  );

  const isProtected = current?.get(settings.isProtected) === true, running = known.jobs[machine.id], isWorking = !!running && !running.failure, isOff = !loadOf(machine) && !isWorking;
  const nameTrouble = name ? nameFlaw(name) : undefined, numberTrouble = number ? numberFlaw(number, cluster.machines) : undefined;
  const isReady = !(areHomeless && !place) && (makesAnother ? !!number && !numberTrouble && !nameTrouble : isOff && !isProtected && typed === machine.name);
  const confirm = () => {
    // Nothing is said of what is as in the backup, except where the volumes of a container go: see `placesOf`.
    const where = place ? { storage: place } : isContainer && set ? placesOf(set) : {};
    const job: Job = {
      is: "restoreBackup", backup: volume.id, volumes: "volumes" in where ? (where.volumes ?? {}) : {},
      changes: { ...changes, storage: "storage" in where ? where.storage : undefined, name: makesAnother ? name || undefined : undefined, pool: makesAnother ? changes.pool : undefined },
      beside: makesAnother ? { id: Number(number), keepsAddresses: !hasNewAddresses } : undefined,
    };
    // One that starts meanwhile is on already.
    const starts = (makesAnother ? startsNew : startsAfter) && !changes.startsMeanwhile;
    if (!makesAnother) return void (starts ? session.launchThenStart(job, machine) : session.launch(job, machine));
    void session.launch(job, machine).then(isDone => {
      const made = session.known.get().cluster?.machines.find(({ id }) => id === Number(number));
      if (!isDone || !made) return;
      open({ is: "machine", id: made.id, tab: "summary" });
      if (starts) void session.launch({ is: "power", action: "start" }, made);
    });
  };
  // Proxmox only does that with a virtual machine on a Proxmox Backup Server.
  const canStartMeanwhile = volume.id.includes(":backup/vm/"), tuning = <Tuning kind={machine.kind} held={set} canStartMeanwhile={canStartMeanwhile} changes={changes} change={change} pools={makesAnother ? pools : []} />;
  return (
    <Sheet icon={Archive} title={`Restaurer la sauvegarde${volume.createdAt ? ` du ${precise(volume.createdAt)}` : ""}`} confirmation={makesAnother ? "Créer la machine" : "Remplacer la machine"} isReady={isReady} isDangerous={!makesAnother} width={580} close={close} confirm={confirm}>
      <ChoiceCards
        label="Ce que la restauration fait" narrowest={200} value={makesAnother ? "another" : "same"} set={choice => setMakesAnother(choice === "another")}
        cards={[{ value: "same", title: "Remplacer la machine", picture: <Way icon={machineIcon(machine)} /> }, { value: "another", title: "Créer une autre machine", picture: <Way icon={machineIcon(machine)} makesAnother /> }]}
      />
      {makesAnother ? (
        <>
          <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) 164px", gap: 12, alignItems: "start" }}>
            <Titled title="Nom"><CheckedField label="Nom" value={name} set={setName} placeholder={set?.get(settings.name(machine.kind)) ?? ""} flaw={nameTrouble} /></Titled>
            <Titled title="Numéro"><CheckedField label="Numéro" inputMode="numeric" value={number} set={setNumber} flaw={numberTrouble} /></Titled>
          </div>
          <div>
            <AnswerRow icon={Network} title="Nouvelles adresses MAC" help="Avec les mêmes, les deux machines ne peuvent pas être allumées ensemble sur le réseau (unique)"><Switch label="Nouvelles adresses MAC" isOn={hasNewAddresses} set={setNewAddresses} /></AnswerRow>
            <KeptAddresses held={set} kind={machine.kind} />
            <AnswerRow icon={Play} title="Démarrer ensuite"><Switch label="Démarrer ensuite" isOn={startsNew} set={setStartsNew} /></AnswerRow>
          </div>
          {hasChoice && field}
          <Advanced>{tuning}</Advanced>
        </>
      ) : isProtected ? <Obstacles obstacles={[{ is: "protected" }]} leave={close} /> : (
        <>
          <BeforeAfter losses={lossesOf(volume.createdAt, valueOf(state.snapshots)?.length ?? 0, isContainer ? current : undefined)} after={{ icon: Archive, title: volume.createdAt ? precise(volume.createdAt) : volume.id, facts: ["Disques et réglages", `${amount(volume.size)} sur ${storage.name}`] }} />
          <div>
            <PowerStep isOff={isOff} isWorking={isWorking} />
            <AnswerRow icon={Play} title="Démarrer ensuite"><Switch label="Démarrer ensuite" isOn={startsAfter} set={setStartsAfter} /></AnswerRow>
          </div>
          {areHomeless && field}
          <Advanced>
            {hasChoice && !areHomeless && field}
            {tuning}
          </Advanced>
          <Titled title={`Écrivez «\u00A0${machine.name}\u00A0» pour confirmer`}><TextField label="Nom de la machine" value={typed} set={setTyped} /></Titled>
        </>
      )}
    </Sheet>
  );
}

/** @param current of a container, whose folders left out of the backups are erased all the same: the disks a virtual machine keeps out of them are only unplugged */
function lossesOf(createdAt: number | undefined, snapshots: number, current: Configuration | undefined): string[] {
  const emptied = current ? disksOf(current).flatMap(volume => (volume.use.is === "folder" && storageOf(volume) && !current.get(disk.isBackedUp(volume.slot)) ? [volume.use.path] : [])) : [];
  return [
    createdAt === undefined ? "Tout ce qu’elle contient est perdu" : `${coarse(Math.max(0, Date.now() / 1000 - createdAt))} de changements perdus`,
    // They go with the disks.
    ...(snapshots ? [`${counted(snapshots, "instantané")} ${snapshots > 1 ? "perdus" : "perdu"}`] : []),
    ...emptied.map(path => `${path} vidé, absent des sauvegardes`),
  ];
}

/** The IP addresses written in the settings, which a copy of the machine has too: Proxmox only makes new hardware ones. */
export function KeptAddresses({ held, kind }: { held: Configuration | undefined; kind: Machine["kind"] }) {
  const addresses = held ? cardsOf(held, kind).flatMap(({ address }) => (address && address !== "dhcp" ? [address.split("/")[0]] : [])) : [];
  return addresses.length > 0 && <AnswerRow icon={TriangleAlert} tint="var(--warning)" title={`Garde l’adresse IP ${addresses.join(", ")}`}><span style={{ color: "var(--secondary)" }}>À changer avant de la démarrer</span></AnswerRow>;
}

/** Turns the machine off without leaving the window. */
function PowerStep({ isOff, isWorking }: { isOff: boolean; isWorking: boolean }) {
  const { session, known, cluster, machine } = useMachine(), last = known.jobs[machine.id], isShutting = !!last && isShutdown(last.job), isPaused = machine.state.is === "paused";
  if (isOff) return <AnswerRow icon={Power} tint="var(--good)" title="Machine éteinte"><Check size={15} strokeWidth={2.6} color="var(--good)" aria-hidden /></AnswerRow>;
  const ask = (action: "shutdown" | "stop") => () => void session.launch({ is: "power", action }, machine);
  return (
    <>
      <AnswerRow icon={Power} tint="var(--warning)" title="Éteindre d’abord la machine">
        <span className={styles.actions}>
          {isWorking ? <span style={{ color: "var(--secondary)" }}>{isShutting ? "Extinction…" : standing(machine, cluster).text}</span> : !isPaused && <Button onClick={ask("shutdown")}>Éteindre</Button>}
          {/* Nothing of what it holds will be kept: when it does not listen, there is no reason to wait. */}
          {(isPaused || isShutting) && <Button onClick={ask("stop")}>Forcer l’arrêt</Button>}
        </span>
      </AnswerRow>
      {last?.failure && (isShutting || (last.job.is === "power" && last.job.action === "stop")) && <Explanation>{last.failure}</Explanation>}
    </>
  );
}

const gibibyte = 1024 ** 3;

/** What can be changed on the way from a backup to a machine. Whatever is left empty is as in the backup. */
export function Tuning({ kind, held, canStartMeanwhile, changes, change, pools }: { kind: Machine["kind"]; held: Configuration | undefined; canStartMeanwhile: boolean; changes: RestoreChanges; change: (news: Partial<RestoreChanges>) => void; pools: Pool[] }) {
  const isVirtual = kind === "virtualMachine", cores = held?.get(settings.cores) ?? (isVirtual ? 1 : undefined);
  return (
    <div>
      <AnswerRow icon={Cpu} title="Cœurs"><NumberField label="Cœurs" min={1} max={8192} value={changes.cores ?? null} set={cores => change({ cores })} placeholder={cores ? String(cores) : ""} /></AnswerRow>
      {isVirtual && <AnswerRow icon={LayoutGrid} title="Sockets"><NumberField label="Sockets" min={1} max={4} value={changes.sockets ?? null} set={sockets => change({ sockets })} placeholder={held ? String(held.get(virtual.sockets)) : ""} /></AnswerRow>}
      <AnswerRow icon={MemoryStick} title="Mémoire">
        <NumberField label="Mémoire" unit="Go" isWhole={false} min={0.016} max={8192} value={changes.memory ? changes.memory / gibibyte : null} set={memory => change({ memory: memory === null ? null : Math.round(memory * 1024) * 1024 ** 2 })} placeholder={held ? `${written(held.get(settings.memory) / gibibyte)}\u00A0Go` : ""} />
      </AnswerRow>
      {!isVirtual && (
        <AnswerRow icon={ShieldOff} title="Conteneur privilégié">
          <Segments label="Conteneur privilégié" choices={[{ value: "", title: "Comme avant" }, { value: "no", title: "Non" }, { value: "yes", title: "Oui" }]} value={changes.isUnprivileged === undefined ? "" : changes.isUnprivileged ? "no" : "yes"} choose={choice => change({ isUnprivileged: choice === "" ? undefined : choice === "no" })} />
        </AnswerRow>
      )}
      <BandwidthRow value={changes.bandwidth ?? null} set={bandwidth => change({ bandwidth })} />
      <PoolRow pools={pools} value={changes.pool ?? ""} set={pool => change({ pool: pool || undefined })} />
      {canStartMeanwhile && (
        <AnswerRow icon={Zap} title="Démarrer pendant la copie" help={"Live restore\u00A0: elle lit dans la sauvegarde ce qui n’est pas encore copié. Si la copie échoue, ce qu’elle a écrit entre-temps est perdu."}>
          <Switch label="Démarrer pendant la copie" isOn={!!changes.startsMeanwhile} set={startsMeanwhile => change({ startsMeanwhile })} />
        </AnswerRow>
      )}
    </div>
  );
}

/** Where a backup goes: into the machine that is there, or into another one beside it. */
const Way = ({ icon, makesAnother }: { icon: LucideIcon; makesAnother?: boolean }) => (
  <div className={styles.way}>
    <IconTile icon={Archive} />
    <ArrowRight size={13} strokeWidth={2.4} />
    <span className={makesAnother ? undefined : styles.over}>
      <IconTile icon={icon} tint={makesAnother ? "var(--accent)" : undefined} />
      <IconTile icon={icon} tint={makesAnother ? undefined : "var(--accent)"} />
    </span>
  </div>
);
