import { useRef, useState } from "react";
import { RefusalNotice } from "../../machines/marks.tsx";
import { readingServices } from "../../proxmox/services.ts";
import { useHost } from "../host.ts";
import { HostCommands } from "../HostCommands.tsx";
import { HostFrame } from "../HostFrame.tsx";
import { useBlock } from "./block.tsx";
import { CertificateBlock } from "./CertificateBlock.tsx";
import { ClockBlock } from "./ClockBlock.tsx";
import { JournalBlock } from "./JournalBlock.tsx";
import { HostsBlock, NamesBlock } from "./NamesBlocks.tsx";
import { OptionsBlock } from "./OptionsBlock.tsx";
import { ServicesBlock } from "./ServicesBlock.tsx";
import { StartupBlock } from "./StartupBlock.tsx";
import { SubscriptionBlock } from "./SubscriptionBlock.tsx";
import { systemState } from "./words.ts";

/** The system of a host: what runs on it and what it says first, then what is set once. */
export function SystemPage() {
  const { session, cluster, node } = useHost(), services = useBlock(readingServices), [service, show] = useState<string>(), [refusal, setRefusal] = useState<string>(), journal = useRef<HTMLDivElement>(null), count = cluster.nodes.length;
  return (
    <HostFrame section="system" state={services.value && systemState(services.value, count)} commands={<HostCommands session={session} cluster={cluster} node={node} refused={setRefusal} />}>
      {refusal && <RefusalNotice dismiss={() => setRefusal(undefined)}>{refusal}</RefusalNotice>}
      <ServicesBlock desk={services} count={count} showJournal={service => { show(service); void journal.current?.scrollIntoView({ behavior: "smooth", block: "start" }); }} />
      <div ref={journal}><JournalBlock services={services.value ?? []} service={service} set={show} /></div>
      <NamesBlock />
      <HostsBlock />
      <ClockBlock />
      <CertificateBlock />
      <StartupBlock />
      <OptionsBlock />
      <SubscriptionBlock />
    </HostFrame>
  );
}
