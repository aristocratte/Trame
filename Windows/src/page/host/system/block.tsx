import { type ReactNode, useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { Block, Explanation } from "../../design/parts.tsx";
import { RefusalNotice } from "../../machines/marks.tsx";
import type { Link } from "../../servers/link.ts";
import { useDesk, useHost } from "../host.ts";

/** One thing read from a host, and what is asked about it. */
export function useBlock<Value>(read: (link: Link, node: string) => Promise<Value>) {
  const { session: { link }, node } = useHost(), desk = useDesk(() => read(link, node), [link, node]), [retry, setRetry] = useState<() => void>();
  /** Does something, then reads again. @param title said meanwhile, for what is not immediate @param correct opens what was typed again, when it is not taken @param request gives the task it starts, when it starts one */
  const send = async (request: (link: Link, node: string) => Promise<unknown>, { title, correct }: { title?: string; correct?: () => void } = {}) => {
    setRetry(undefined);
    const isDone = title ? await desk.follow(title, async () => { const task = await request(link, node); return typeof task === "string" ? task : undefined; }) : await desk.ask(() => request(link, node));
    if (!isDone && correct) setRetry(() => correct);
  };
  return { ...desk, send, retry };
}
export type BlockDesk<Value> = ReturnType<typeof useBlock<Value>>;

/** A block about what a desk has read. What Proxmox has refused shows above it. */
export function DeskBlock<Value>({ title, desk, actions, children }: { title: string; desk: BlockDesk<Value>; actions?: (value: Value) => ReactNode; children: (value: Value) => ReactNode }) {
  const { value, failure, refusal, retry, work } = desk, dismiss = () => desk.setRefusal(undefined);
  return (
    <>
      {refusal && <RefusalNotice dismiss={dismiss} action={retry && <Button onClick={() => { dismiss(); retry(); }}>Corriger</Button>}>{refusal}</RefusalNotice>}
      <Block title={title} count={work && `${work}…`} actions={value !== undefined && actions && <div style={{ display: "flex", gap: 8 }} inert={!!work}>{actions(value)}</div>}>
        {failure ? <Explanation>{failure}</Explanation> : value !== undefined && children(value)}
      </Block>
    </>
  );
}
