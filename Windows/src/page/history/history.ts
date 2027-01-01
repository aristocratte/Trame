import { useEffect, useState } from "react";
import type { Refusal } from "../../bridge.ts";
import type { Sample, Span } from "../proxmox/history.ts";
import { Unread } from "../servers/link.ts";
import { type Trace, trace } from "./trace.ts";

export type History = {
  /** Whatever the period on show, the latest measures are in the last hour. Oldest first. */
  lastHour: Sample[];
  trace: Trace | undefined;
  failure: Refusal | undefined;
};

const nothing: History = { lastHour: [], trace: undefined, failure: undefined };

/**
 * What Proxmox has measured, read again every minute: that is how often it adds a measure.
 * @param source what is measured: two with the same name are the same thing
 */
export function useHistory(source: string, measure: (span: Span) => Promise<Sample[]>, span: Span): History {
  const [read, setRead] = useState({ source, history: nothing });
  useEffect(() => {
    let timer: ReturnType<typeof setTimeout>, isOver = false;
    const learn = (news: (before: History) => History) => setRead(before => ({ source, history: news(before.source === source ? before.history : nothing) }));
    const read = async () => {
      try {
        const [recent, asked] = await Promise.all([measure("hour"), span === "hour" ? undefined : measure(span)]);
        if (isOver) return;
        learn(() => ({ lastHour: recent, trace: trace(asked ?? recent, span, Date.now() / 1000), failure: undefined }));
        timer = setTimeout(read, 60_000);
      } catch (error) {
        if (!(error instanceof Unread)) throw error;
        // A network that hiccups does not take away what has been read.
        if (isOver) return;
        learn(before => ({ ...before, failure: error.refusal }));
        timer = setTimeout(read, 10_000);
      }
    };
    void read();
    return () => {
      isOver = true;
      clearTimeout(timer);
    };
    // Only what is measured counts, not who was asked to.
  }, [source, span]);
  // Nothing of one may show under the name of another.
  return read.source === source ? read.history : nothing;
}
