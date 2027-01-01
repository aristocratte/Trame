import { Explanation } from "../../design/parts.tsx";
import { useMachine } from "../context.ts";
import { failureOf, valueOf } from "../file.ts";
import { useSnippets } from "../rows.tsx";
import { BehaviourBlock } from "./BehaviourBlock.tsx";
import { CloudInitBlock } from "./CloudInitBlock.tsx";
import { ContainerConsoleBlock, ContainerRightsBlock, ContainerSystemBlock } from "./ContainerBlocks.tsx";
import { StartupBlock } from "./StartupBlock.tsx";
import { SystemBlock } from "./SystemBlock.tsx";

/** How the machine behaves, apart from what it is made of. */
export function OptionsPage() {
  const { machine, state } = useMachine(), snippets = useSnippets(), failure = failureOf(state.setup);
  if (failure) return <Explanation>{failure}</Explanation>;
  if (!valueOf(state.setup)) return null;
  return (
    <>
      <StartupBlock />
      {machine.kind === "container" ? (
        <>
          <ContainerSystemBlock />
          <ContainerRightsBlock />
          <ContainerConsoleBlock />
        </>
      ) : (
        <>
          <SystemBlock />
          <CloudInitBlock snippets={snippets} />
        </>
      )}
      <BehaviourBlock snippets={snippets} />
    </>
  );
}
