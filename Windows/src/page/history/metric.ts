import { amount, percent, perSecond } from "../design/format.ts";
import type { Sample } from "../proxmox/history.ts";
import { amountMarks, shareMarks, speedMarks } from "./scale.ts";
import type { Trace } from "./trace.ts";

/** What keeps its colour wherever it is shown: see `--processor` and the others. */
export type Metric = "processor" | "memory" | "network" | "disk";

/** One line of a chart. */
export type Line = { name: string; /** After an amount: `349 o/s envoyés`. */ participle: string; color: string; value: (sample: Sample) => number };

type Measure = { title: string; lines: [Line, ...Line[]]; text: (value: number) => string; marks: (trace: Trace) => number[] };

const peakOf = (trace: Trace, lines: Line[]) => Math.max(0, ...trace.stretches.flat().flatMap(sample => lines.map(line => line.value(sample))));

const processor: Line = { name: "Processeur", participle: "", color: "var(--processor)", value: sample => sample.processor };
const memory: Line = { name: "Mémoire", participle: "", color: "var(--memory)", value: sample => sample.memory.used };
const received: Line = { name: "Reçu", participle: "reçus", color: "var(--network)", value: sample => sample.received };
const sent: Line = { name: "Envoyé", participle: "envoyés", color: "var(--network-back)", value: sample => sample.sent };

const written: Line = { name: "Écrit", participle: "écrits", color: "var(--disk)", value: sample => sample.written };
const read: Line = { name: "Lu", participle: "lus", color: "var(--disk-back)", value: sample => sample.read };

export const measures: Record<Metric, Measure> = {
  processor: { title: "Processeur", lines: [processor], text: percent, marks: trace => shareMarks(peakOf(trace, [processor])) },
  // What there is may have changed on the way.
  memory: { title: "Mémoire", lines: [memory], text: amount, marks: trace => amountMarks(Math.max(0, ...trace.stretches.flat().map(sample => sample.memory.total))) },
  network: { title: "Réseau", lines: [received, sent], text: perSecond, marks: trace => speedMarks(peakOf(trace, [received, sent])) },
  disk: { title: "Disque", lines: [written, read], text: perSecond, marks: trace => speedMarks(peakOf(trace, [written, read])) },
};

export const average = (trace: Trace, line: Line): number => {
  const samples = trace.stretches.flat();
  return samples.length ? samples.reduce((sum, sample) => sum + line.value(sample), 0) / samples.length : 0;
};
export const peak = (trace: Trace, line: Line): number => peakOf(trace, [line]);
