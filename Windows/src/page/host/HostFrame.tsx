import type { ReactNode } from "react";
import { Picker } from "../design/controls.tsx";
import { IconTile, PageHeader } from "../design/parts.tsx";
import { Page } from "../shell/Page.tsx";
import type { Section } from "../shell/place.ts";
import { sectionWords } from "../shell/sections.ts";
import { remembered } from "../store.ts";
import { useHost } from "./host.ts";

/** Stays the same from one section to the next. */
export const chosenHost = remembered<string>("host", "");

type Props = { section: Section; /** Whether the page is about one host rather than all of them. */ isAboutOne?: boolean; state?: { text: string; tint: string } | undefined; facts?: (string | undefined)[]; /** What can be done there, at the right of the title. */ commands?: ReactNode; isFilled?: boolean; children: ReactNode };
/** The header and the blocks of a page about the server. */
export function HostFrame({ section, isAboutOne = true, state, facts, commands, isFilled = false, children }: Props) {
  const { session, cluster, node } = useHost(), { title, icon } = sectionWords[section];
  return (
    <Page part={`${section} ${node}`} isFilled={isFilled} header={
      <PageHeader tile={<IconTile icon={icon} side={42} />} title={title} state={state} facts={facts?.some(Boolean) ? facts : [session.server.name]}>
        {isAboutOne && cluster.nodes.length > 1 && <Picker label="Serveur" value={node} choices={cluster.nodes.map(({ id }) => ({ value: id, title: id }))} set={chosenHost.set} />}
        {commands}
      </PageHeader>
    }>{children}</Page>
  );
}
