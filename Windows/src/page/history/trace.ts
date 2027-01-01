import type { Sample, Span } from "../proxmox/history.ts";
import { reaches } from "./span.ts";

/** The measures of one period, ready to be drawn: few enough for a line to be read, and cut where nothing was measured. */
export type Trace = {
  span: Span;
  start: number;
  end: number;
  /** Each follows the other without a hole. Oldest first. */
  stretches: Sample[][];
  /** Between two measures. */
  step: number;
  /** Its last measure is the present. */
  isFresh: boolean;
};

/** More would be a scribble. */
const capacity = 96;

/** @param now where the period ends, unless the last measure is fresh: the line then goes to the edge. */
export function trace(samples: Sample[], span: Span, now: number): Trace {
  const { duration, usualStep } = reaches[span];
  const gaps = samples.slice(1).map((sample, index) => sample.at - samples[index]!.at).filter(gap => gap > 0);
  const finest = gaps.length ? Math.min(...gaps) : usualStep, step = finest * Math.max(1, Math.ceil(duration / finest / capacity));
  const averages = averaged(samples, step), last = averages.at(-1)?.at;
  const isFresh = last !== undefined && now - last <= Math.max(300, step * 2), end = isFresh ? last : now, start = end - duration;
  const stretches: Sample[][] = [];
  for (const sample of averages.filter(({ at }) => at >= start && at <= end)) {
    const before = stretches.at(-1)?.at(-1);
    if (before && sample.at - before.at <= step * 1.6) stretches.at(-1)!.push(sample);
    else stretches.push([sample]);
  }
  return { span, start, end, stretches, step, isFresh };
}

/** 0 at the start of the period, 1 at its end. */
export const position = ({ start, end }: Trace, at: number): number => (at - start) / (end - start);

/** What was measured at a moment. Nothing when nothing was. */
export function sampleAt({ stretches, step }: Trace, at: number): Sample | undefined {
  let nearest: Sample | undefined;
  for (const sample of stretches.flat()) if (!nearest || Math.abs(sample.at - at) < Math.abs(nearest.at - at)) nearest = sample;
  return nearest && Math.abs(nearest.at - at) <= step * 0.8 ? nearest : undefined;
}

/** One for each step of the clock, whatever the moment of the first: a chart read again a minute later keeps its shape. */
function averaged(samples: Sample[], step: number): Sample[] {
  const groups = new Map<number, Sample[]>();
  for (const sample of samples) {
    const turn = Math.floor(sample.at / step);
    groups.set(turn, [...(groups.get(turn) ?? []), sample]);
  }
  return [...groups.values()].map(group => {
    const mean = (value: (sample: Sample) => number) => group.reduce((sum, sample) => sum + value(sample), 0) / group.length;
    return {
      at: mean(({ at }) => at), processor: mean(({ processor }) => processor),
      memory: { used: mean(({ memory }) => memory.used), total: Math.max(...group.map(({ memory }) => memory.total)) },
      received: mean(({ received }) => received), sent: mean(({ sent }) => sent), read: mean(({ read }) => read), written: mean(({ written }) => written),
    };
  });
}
