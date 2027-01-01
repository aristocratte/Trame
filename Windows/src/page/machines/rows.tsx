import { type ReactNode, useEffect, useState } from "react";
import { CheckedField, type Choice, NumberField, Picker, Switch, TextField } from "../design/controls.tsx";
import { volumesOn } from "../proxmox/calls.ts";
import { storagesWithin } from "../proxmox/cluster.ts";
import type { Setting } from "../proxmox/configuration/configuration.ts";
import { storageOf } from "../proxmox/configuration/disks.ts";
import { isAtLeast } from "../proxmox/host.ts";
import type { Rule } from "../proxmox/typed.ts";
import { fileName } from "../proxmox/volumes.ts";
import { attempt } from "../servers/link.ts";
import { useMachine } from "./context.ts";
import { configurationOf, keptOf } from "./file.ts";
import { OptionRow } from "./marks.tsx";
import type { Option } from "./option.ts";

// The rows of a machine's settings: each reads and writes one of them.

/** One setting of the machine on show, and the way to change it. */
export function useSetting<Value>(setting: Setting<Value>): [Value, (value: Value) => void] {
  const { file, state } = useMachine();
  return [configurationOf(state).get(setting), value => file.set(setting, value)];
}

/** The host of the machine, as soon as it has said so. */
export function useVersion(): (wanted: string) => boolean {
  const { known, machine } = useMachine();
  return wanted => isAtLeast(known.hosts[machine.node]?.version, wanted);
}

type RowProps<Value> = { option: Option<Value>; help?: string | undefined };

export function SwitchRow({ option, help }: RowProps<boolean>) {
  const [isOn, set] = useSetting(option.setting);
  return <OptionRow option={option} help={help}><Switch label={option.title} isOn={isOn} set={set} /></OptionRow>;
}

const usualWidth = 172;

export function PickerRow<Value extends string>({ option, help, choices, width = usualWidth }: RowProps<Value> & { choices: readonly Choice<Value>[]; width?: number }) {
  const [value, set] = useSetting(option.setting);
  return <OptionRow option={option} help={help}><Picker label={option.title} value={value} choices={choices} set={set} width={width} /></OptionRow>;
}

export function NumberRow({ option, help, ...field }: RowProps<number | null> & { unit?: string; min?: number; max?: number; isWhole?: boolean; placeholder?: string; width?: number }) {
  const [value, set] = useSetting(option.setting);
  return <OptionRow option={option} help={help}><NumberField label={option.title} value={value} set={set} {...field} /></OptionRow>;
}

/** A number Proxmox always has: empty is the usual one. */
export function CountRow({ option, help, usual, ...field }: RowProps<number> & { usual: number; unit?: string; min?: number; max?: number; width?: number }) {
  const [value, set] = useSetting(option.setting);
  return <OptionRow option={option} help={help}><NumberField label={option.title} value={value === usual ? null : value} set={typed => set(typed ?? usual)} placeholder={String(usual)} {...field} /></OptionRow>;
}

/** @param usual what an empty field stands for, when it has to be written out */
export function TextRow({ option, help, placeholder = "", usual = "", width = usualWidth, ...field }: RowProps<string> & { placeholder?: string; usual?: string; width?: number; type?: string }) {
  const [value, set] = useSetting(option.setting);
  return <OptionRow option={option} help={help}><TextField label={option.title} value={value === usual ? "" : value} set={typed => set(typed || usual)} placeholder={placeholder} style={{ width }} {...field} /></OptionRow>;
}

/** For a text that Proxmox is particular about. */
export const GuardedRow = ({ option, help, ...field }: RowProps<string> & { rule: Rule; placeholder?: string; usual?: string }) => (
  <OptionRow option={option} help={help}><GuardedField option={option} {...field} /></OptionRow>
);

/** Only lets through what Proxmox would take. What is not right yet stays in the field, and the machine keeps what it had. */
function GuardedField({ option, rule, placeholder = "", usual = "" }: { option: Option<string>; rule: Rule; placeholder?: string; usual?: string }) {
  const { state } = useMachine(), [written, set] = useSetting(option.setting), [draft, setDraft] = useState<{ text: string; given: string; round: number }>();
  const shown = draft && draft.given === written && draft.round === state.discards ? draft.text : written === usual ? "" : written, read = (text: string) => (text.trim() ? rule.read(text.trim()) : usual);
  const type = (text: string) => {
    const given = read(text) ?? keptOf(state).get(option.setting);
    setDraft({ text, given, round: state.discards });
    if (given !== written) set(given);
  };
  return <CheckedField label={option.title} value={shown} set={type} placeholder={placeholder} style={{ width: usualWidth }} flaw={read(shown) === undefined ? rule.flaw : undefined} />;
}

/** Small files somebody has put on the host: scripts, parts of a cloud-init configuration. */
export function useSnippets(): string[] {
  const { session, cluster, machine } = useMachine(), [found, setFound] = useState<string[]>([]);
  useEffect(() => {
    const storages = storagesWithin(cluster, machine.node, "snippets");
    void Promise.all(storages.map(({ name }) => attempt(() => volumesOn(session.link, { node: machine.node, name }, { content: "snippets" })))).then(answers => setFound(answers.flatMap(answer => ("value" in answer ? answer.value.map(({ id }) => id) : [])).sort()));
  }, [session, machine.id]);
  return found;
}

/** A row to choose one of these files, or none. */
export function SnippetRow({ option, help, snippets }: RowProps<string> & { snippets: string[] }) {
  const [value, set] = useSetting(option.setting);
  // The one in use may be on a storage that does not answer.
  const files = !value || snippets.includes(value) ? snippets : [value, ...snippets];
  return (
    <OptionRow option={option} help={help}>
      {files.length ? <Picker label={option.title} value={value} set={set} width={usualWidth} choices={[{ value: "", title: "Aucun" }, ...files.map(file => ({ value: file, title: fileName(file) }))]} /> : <Aside>Aucun extrait sur l’hôte</Aside>}
    </OptionRow>
  );
}
export const snippetStorage = (volume: string): string => storageOf({ volume }) ?? "";

/** In the place of a control, when there is nothing to choose. */
export const Aside = ({ children, tint = "var(--secondary)" }: { children: ReactNode; tint?: string }) => <span style={{ color: tint }}>{children}</span>;
