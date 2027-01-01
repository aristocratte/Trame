import { Explanation } from "../../design/parts.tsx";
import { useMachine } from "../context.ts";
import { failureOf, valueOf } from "../file.ts";
import { CardsBlock } from "./CardsBlock.tsx";
import { DevicesBlock } from "./DevicesBlock.tsx";
import { DisplayBlock } from "./DisplayBlock.tsx";
import { DrivesBlock } from "./DrivesBlock.tsx";
import { FirmwareBlock } from "./FirmwareBlock.tsx";
import { MemoryBlock } from "./MemoryBlock.tsx";
import { ProcessorBlock } from "./ProcessorBlock.tsx";

/** What the machine is made of. */
export function HardwarePage() {
  const { machine, state } = useMachine(), failure = failureOf(state.setup);
  if (failure) return <Explanation>{failure}</Explanation>;
  if (!valueOf(state.setup)) return null;
  return (
    <>
      <ProcessorBlock />
      <MemoryBlock />
      <DrivesBlock />
      <CardsBlock />
      {machine.kind === "virtualMachine" && (
        <>
          <DisplayBlock />
          <FirmwareBlock />
        </>
      )}
      <DevicesBlock />
    </>
  );
}
