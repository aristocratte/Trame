import { Lock } from "lucide-react";
import { useState } from "react";
import type { RootStep } from "../../bridge.ts";
import { TextField } from "../design/controls.tsx";
import { Sheet } from "../design/overlays.tsx";
import { Explanation } from "../design/parts.tsx";
import { useStore } from "../store.ts";
import type { Link, RootQuestion } from "./link.ts";
import { explain } from "./refusal.ts";

/** Asks for the password of root when Proxmox would not take a token. What was refused then goes through by itself. */
export function RootSheet({ link, server }: { link: Link; server: string }) {
  const question = useStore(link.rootQuestion);
  return question && <Asked key={question.refusal} question={question} link={link} server={server} />;
}

function Asked({ question, link, server }: { question: RootQuestion; link: Link; server: string }) {
  const [wantsCode, setWantsCode] = useState(false), [typed, setTyped] = useState(""), [isWorking, setWorking] = useState(false), [failure, setFailure] = useState<string>();
  const send = async () => {
    setWorking(true);
    const step: RootStep = await (wantsCode ? window.trame.confirmRoot(link.server, typed) : window.trame.enterAsRoot(link.server, typed));
    setWorking(false);
    setTyped("");
    setFailure(undefined);
    if (step.kind === "in") return question.answer(true);
    if (step.kind === "code") return setWantsCode(true);
    setFailure(step.refusal.kind !== "signIn" ? explain(step.refusal) : wantsCode ? "Code refusé." : "Mot de passe refusé.");
  };
  return (
    <Sheet icon={Lock} title={wantsCode ? "Code de root" : "Mot de passe de root"} confirmation="Continuer" isReady={!!typed && !isWorking} width={440} close={() => question.answer(false)} confirm={() => { void send(); return false; }}>
      <p title={question.refusal} style={{ color: "var(--secondary)" }}>{`Proxmox réserve cette action à root sur ${server}`}</p>
      {wantsCode
        ? <TextField key="code" label="Code à six chiffres" inputMode="numeric" value={typed} set={text => setTyped(text.replace(/\D/g, "").slice(0, 6))} disabled={isWorking} autoFocus />
        : <TextField key="password" label="Mot de passe" type="password" value={typed} set={setTyped} disabled={isWorking} autoFocus />}
      {failure && <Explanation>{failure}</Explanation>}
    </Sheet>
  );
}
