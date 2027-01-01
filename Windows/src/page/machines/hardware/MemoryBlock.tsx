import { Advanced, NumberField, Picker, Switch } from "../../design/controls.tsx";
import { amount } from "../../design/format.ts";
import { Block } from "../../design/parts.tsx";
import { loadOf } from "../../proxmox/cluster.ts";
import { container, settings, virtual } from "../../proxmox/configuration/settings.ts";
import { useMachine } from "../context.ts";
import { configurationOf, keptOf, valueOf } from "../file.ts";
import { MarkOf, OptionGrid, OptionRow, useWanted } from "../marks.tsx";
import { SwitchRow, useSetting, useVersion } from "../rows.tsx";
import { memory } from "./entries.ts";
import styles from "./hardware.module.css";
import { guaranteedIn, pageOf, readMemory, sayMemory, withHugePages } from "./memory.ts";
import { FigureField, ShareEditor } from "./ShareEditor.tsx";
import { leastOf, nearest, supplyOf } from "./share.ts";

/** What a machine gets of its host's memory. */
export function MemoryBlock() {
  const { file, state, cluster, machine } = useMachine(), configuration = configurationOf(state), isVirtual = machine.kind === "virtualMachine", size = configuration.get(settings.memory), guaranteed = isVirtual ? guaranteedIn(configuration) : undefined;
  const supply = supplyOf({ is: "memory", by: isVirtual ? pageOf(configuration) : 1024 ** 2 }, machine, cluster), held = loadOf(machine) ? (valueOf(state.setup)?.current.get(settings.memory) ?? 0) : 0;
  const set = ({ amount, guaranteed: least }: { amount: number; guaranteed?: number | undefined }) => file.edit(configuration => (least === undefined ? configuration : configuration.with(virtual.minimumMemory, least)).with(settings.memory, amount));
  return (
    <Block title="Mémoire" actions={<span className={styles.aside}>{[machine.node, supply.total && amount(supply.total)].filter(Boolean).join(", ")}</span>}>
      <div className={styles.column}>
        <ShareEditor
          option={memory.size} options={[memory.size, ...(isVirtual ? [] : [memory.swap])]} supply={supply} color="var(--memory)" portion={{ amount: size, held, guaranteed }} set={set}
          aside={isVirtual ? guaranteed !== undefined && (
            // What the host always leaves it, when it may take back the rest.
            <span title={"Ce que l’hôte lui laisse même quand il manque de mémoire. Dans Proxmox\u00A0: balloon."} style={{ display: "contents" }}>
              jamais moins de
              <FigureField label="Mémoire garantie" shown={sayMemory(guaranteed)} read={text => bounded(readMemory(text, guaranteed, supply.total), leastOf(supply.good), size)} set={least => file.set(virtual.minimumMemory, least)} />
              <MarkOf of={memory.squeeze} />
            </span>
          ) : <Swap host={supply.total} />}
        />
        {isVirtual && <Options />}
      </div>
    </Block>
  );
}

const bounded = (value: number | undefined, least: number, most: number) => (value === undefined ? undefined : Math.min(most, Math.max(least, value)));

/** What a container may put on the disk of its host once its memory is full. */
function Swap({ host }: { host: number | undefined }) {
  const [swap, set] = useSetting(container.swap);
  return <>et <FigureField label={memory.swap.title} shown={sayMemory(swap)} read={text => readMemory(text, swap, host)} set={set} /> de swap <MarkOf of={memory.swap} /></>;
}

/** What the host may do with the memory of a virtual machine. */
function Options() {
  const { file, state } = useMachine(), configuration = configurationOf(state), kept = keptOf(state), least = configuration.get(virtual.minimumMemory), guaranteed = guaranteedIn(configuration), isRecent = useVersion()("9.1");
  const pages = configuration.get(virtual.hugePages), shares = configuration.get(virtual.memoryShares), good = { is: "memory", by: pageOf(configuration) } as const;
  const squeeze = (isOn: boolean) =>
    // Back to how it was, rather than with a balloon nobody asked for.
    file.set(virtual.minimumMemory, isOn ? Math.max(leastOf(good), nearest(good, configuration.get(settings.memory) / 2)) : kept.get(virtual.minimumMemory) === 0 ? 0 : null);
  const used = [guaranteed !== undefined && memory.squeeze, least === 0 && memory.balloon, pages && memory.pages, isRecent && !configuration.get(virtual.mergesMemory) && memory.merges].flatMap(option => (option ? [option.title] : []));
  return (
    <Advanced used={used} isWanted={useWanted([memory.squeeze, memory.shares, memory.balloon, memory.pages, memory.keepsPages])}>
      <OptionGrid>
        <OptionRow option={memory.squeeze} help={"Quand l’hôte manque de mémoire, il peut en reprendre une partie. Dans Proxmox\u00A0: balloon."}><Switch label={memory.squeeze.title} isOn={guaranteed !== undefined} set={squeeze} /></OptionRow>
        {guaranteed !== undefined && (
          <OptionRow option={memory.shares} help={"Plus elle est haute, plus la machine garde sa mémoire quand l’hôte en manque. Dans Proxmox\u00A0: shares."}>
            <NumberField label={memory.shares.title} value={shares === 1000 ? null : shares} set={typed => file.set(virtual.memoryShares, typed ?? 1000)} max={50_000} placeholder="1000" />
          </OptionRow>
        )}
        <OptionRow option={memory.balloon} help="Dit à l’hôte ce que la machine utilise vraiment, et lui permet d’en reprendre."><Switch label={memory.balloon.title} isOn={least !== 0} set={isOn => file.set(virtual.minimumMemory, isOn ? null : 0)} disabled={guaranteed !== undefined} /></OptionRow>
        <OptionRow option={memory.pages} help="Accélère les grosses machines. L’hôte doit en avoir réservé, et NUMA s’active avec.">
          <Picker label={memory.pages.title} value={pages} set={size => file.edit(configuration => withHugePages(configuration, size, kept))} width={130} choices={[{ value: "", title: "Non" }, { value: "any", title: "Au mieux" }, { value: "2", title: "De 2\u00A0Mo" }, { value: "1024", title: "De 1\u00A0Go" }]} />
        </OptionRow>
        {pages && <SwitchRow option={memory.keepsPages} help={"Ne les rend pas à l’hôte quand la machine s’éteint\u00A0: elles serviront au prochain démarrage."} />}
        {isRecent && <SwitchRow option={memory.merges} help={"L’hôte ne garde qu’une fois ce que plusieurs machines ont en commun. Dans Proxmox\u00A0: KSM."} />}
      </OptionGrid>
    </Advanced>
  );
}
