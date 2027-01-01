import { Cable, Eraser, Folder, HardDrive, Heart, Hourglass, Layers, Plus, SquareDashed, SquareSplitHorizontal, Table2, Trash2 } from "lucide-react";
import { useEffect, useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { amount, amountOf, percent } from "../../design/format.ts";
import { Gauge } from "../../design/Gauge.tsx";
import { MoreMenu, Sheet } from "../../design/overlays.tsx";
import { Block, Explanation, Fact, ListRow, StateText } from "../../design/parts.tsx";
import { TypedNameSheet } from "../../design/TypedNameSheet.tsx";
import { failureOf, type Reading, reading, valueOf } from "../../machines/file.ts";
import { RefusalNotice } from "../../machines/marks.tsx";
import { isTight, share } from "../../proxmox/cluster.ts";
import { destroyPool, type DiskPool, type Fact as Said, type HostDisk, isFreeDisk, prepareDisk, readingDisks, readingPoolsOfDisks, readingReport, wipeDisk } from "../../proxmox/hostDisks.ts";
import { withDe } from "../../words/french.ts";
import { useDesk, useHost } from "../host.ts";
import styles from "../host.module.css";
import { HostFrame } from "../HostFrame.tsx";
import { PlanSheet } from "./PlanSheet.tsx";
import { contentsOf, healthWords, holdsSystem, isDegraded, isInUse, linesOf, nameOf, natureOf, poolNature, shortPath } from "./words.ts";

type Opened = { is: "report" | "wipe"; disk: HostDisk } | { is: "plan" } | { is: "destroy"; pool: DiskPool };

/** The disks that are really in a host: how they are, what is on them, and what is made of them. */
export function DisksPage() {
  const { session: { link }, cluster, node } = useHost(), disks = useDesk(() => readingDisks(link, node), [link, node]), pools = useDesk(() => readingPoolsOfDisks(link, node), [link, node]), [sheet, setSheet] = useState<Opened>(), close = () => setSheet(undefined), free = disks.value?.filter(isFreeDisk) ?? [], isBusy = !!disks.work;
  const follow = (title: string, begin: () => Promise<string>) => void disks.follow(title, begin).then(pools.load);
  return (
    <HostFrame section="disks" state={disks.work ? { text: `${disks.work}…`, tint: "var(--accent)" } : undefined} commands={disks.value && <Button weight="primary" icon={Plus} disabled={!free.length || isBusy} title={free.length ? undefined : "Tous les disques servent déjà"} onClick={() => setSheet({ is: "plan" })}>Nouvel espace</Button>}>
      {disks.refusal && <RefusalNotice dismiss={() => disks.setRefusal(undefined)}>{disks.refusal}</RefusalNotice>}
      {disks.failure && <Explanation>{disks.failure}</Explanation>}
      {disks.value?.map(disk => <DiskBlock key={disk.path} disk={disk} isBusy={isBusy} open={is => setSheet({ is, disk })} prepare={() => follow(`Préparation ${withDe(nameOf(disk))}`, () => prepareDisk(link, node, disk.path))} />)}
      {pools.failure && <Explanation>{pools.failure}</Explanation>}
      {pools.value && (
        <Block title="Espaces" count={pools.value.length}>
          <div inert={isBusy}>
            {pools.value.map(pool => {
              const storages = cluster.storages.filter(storage => (storage.node === node && storage.name === pool.name) || (pool.group === "pve" && storage.name === "local-lvm")), { usage } = pool;
              return (
                <ListRow key={`${pool.kind} ${pool.name}`} icon={pool.kind === "directory" ? Folder : Layers} {...(isDegraded(pool) ? { tint: "var(--danger)" } : {})} title={pool.name} detail={[poolNature(pool), isDegraded(pool) && pool.state, ...storages.map(({ name }) => `stockage ${name}`), pool.members.map(shortPath).join(", ")].filter(Boolean).join("\u2003")}>
                  {usage && <span className={styles.figures}><div><Gauge reading={share(usage)} color={isTight(usage) && pool.kind !== "lvm" ? "var(--warning)" : "var(--disk)"} /></div><b>{amountOf(usage.used, usage.total)}</b></span>}
                  <MoreMenu label="Autres actions" families={[[{ title: holdsSystem(pool) ? "Détruire (le serveur est installé dessus)" : "Détruire…", icon: Trash2, isDangerous: true, isOff: holdsSystem(pool), choose: () => setSheet({ is: "destroy", pool }) }]]} />
                </ListRow>
              );
            })}
          </div>
        </Block>
      )}
      {sheet?.is === "report" && <ReportSheet disk={sheet.disk} close={close} />}
      {sheet?.is === "plan" && <PlanSheet disks={free} follow={follow} close={close} />}
      {sheet?.is === "wipe" && <TypedNameSheet icon={Eraser} title={`Effacer ${nameOf(sheet.disk)}`} loss={`Tout ce qu’il contient sera perdu pour de bon\u00A0: ${contentsOf(sheet.disk)}.`} name={shortPath(sheet.disk.path)} confirmation="Effacer le disque" close={close} confirm={() => follow(`Effacement ${withDe(nameOf(sheet.disk))}`, () => wipeDisk(link, node, sheet.disk.path))} />}
      {sheet?.is === "destroy" && <TypedNameSheet icon={Trash2} title={`Détruire ${sheet.pool.name}`} loss="Tout ce qu’il contient sera perdu pour de bon, les disques des machines compris. Le stockage qui l’utilise disparaît aussi." name={sheet.pool.name} confirmation="Détruire" close={close} confirm={() => follow(`Destruction ${withDe(sheet.pool.name)}`, () => destroyPool(link, node, sheet.pool))} />}
    </HostFrame>
  );
}

function DiskBlock({ disk, isBusy, open, prepare }: { disk: HostDisk; isBusy: boolean; open: (sheet: "report" | "wipe") => void; prepare: () => void }) {
  const { life, path, partitions } = disk, isFree = isFreeDisk(disk);
  return (
    <Block title={nameOf(disk)} count={natureOf(disk)} actions={
      <div style={{ display: "flex", gap: 8 }} inert={isBusy}>
        <Button onClick={() => open("report")}>Examiner</Button>
        <MoreMenu label="Autres actions" families={[[
          { title: isFree ? (disk.hasPartitionTable ? "Préparer (c’est déjà fait)" : "Préparer (GPT)") : "Préparer (il contient déjà quelque chose)", icon: Table2, isOff: !isFree || disk.hasPartitionTable, choose: prepare },
          { title: isInUse(disk) ? "Effacer (le serveur s’en sert)" : "Effacer…", icon: Eraser, isDangerous: true, isOff: isInUse(disk), choose: () => open("wipe") },
        ]]} />
      </div>
    }>
      <div className={styles.halves}>
        <dl>
          <Fact icon={Heart} title="Santé"><StateText {...healthWords[disk.health]} /></Fact>
          {life !== undefined && <Fact icon={Hourglass} title="Vie restante"><span className={styles.figures}><div><Gauge reading={life} color={life < 0.15 ? "var(--danger)" : "var(--good)"} /></div>{percent(life)}</span></Fact>}
          <Fact icon={Cable} title="Branché en">{shortPath(path)}</Fact>
        </dl>
        <dl>
          {!partitions.length && <Fact icon={SquareDashed} title="Contenu">{disk.use ?? "Vide, prêt à servir"}</Fact>}
          {partitions.map(({ path, use, size }) => <Fact key={path} icon={SquareSplitHorizontal} title={shortPath(path)}>{`${use ?? "Inutilisée"}\u2003${amount(size)}`}</Fact>)}
        </dl>
      </div>
    </Block>
  );
}

/** All that a disk says of itself, what matters first. */
function ReportSheet({ disk, close }: { disk: HostDisk; close: () => void }) {
  const { session: { link }, node } = useHost(), [answer, setAnswer] = useState<Reading<Said[]>>(), failure = failureOf(answer), lines = linesOf(valueOf(answer) ?? []);
  useEffect(() => void reading(() => readingReport(link, node, disk.path)).then(setAnswer), []);
  return (
    <Sheet icon={HardDrive} title={nameOf(disk)} width={520} close={close}>
      <StateText {...healthWords[disk.health]} />
      {failure && <Explanation>{failure}</Explanation>}
      {valueOf(answer) && !lines.length && <span style={{ color: "var(--secondary)" }}>Ce disque ne dit rien de plus</span>}
      <div className={styles.report}>{lines.map(({ title, value, isKnown, isFailing }, index) => <div key={index} data-known={isKnown} data-failing={isFailing}><span>{title}</span><b>{value}</b></div>)}</div>
    </Sheet>
  );
}
