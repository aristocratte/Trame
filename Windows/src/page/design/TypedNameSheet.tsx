import type { LucideIcon } from "lucide-react";
import { type ReactNode, useState } from "react";
import { TextField, Titled } from "./controls.tsx";
import { Sheet } from "./overlays.tsx";

/** Before something is lost for good: its name has to be written. @param loss what goes with it */
export function TypedNameSheet({ icon, title, loss, name, confirmation, close, confirm, children }: { icon: LucideIcon; title: string; loss: string; name: string; confirmation: string; close: () => void; confirm: () => void; children?: ReactNode }) {
  const [typed, setTyped] = useState("");
  return (
    <Sheet icon={icon} title={title} confirmation={confirmation} isReady={typed === name} isDangerous width={500} close={close} confirm={confirm}>
      <p style={{ color: "var(--secondary)" }}>{loss}</p>
      {children}
      <Titled title={`Écrivez «\u00A0${name}\u00A0» pour confirmer`}><TextField label="Nom" value={typed} set={setTyped} autoFocus spellCheck={false} /></Titled>
    </Sheet>
  );
}
