import { ChevronsUpDown, Globe, Hash, KeyRound, type LucideIcon, User } from "lucide-react";
import { type FormEvent, type InputHTMLAttributes, type ReactNode, useEffect, useId, useRef, useState } from "react";
import type { Realm, Server, SignIn, SignInField, SignInStep } from "../../../bridge.ts";
import { Button } from "../../design/buttons.tsx";
import { Explanation } from "../../design/parts.tsx";
import { explain } from "../refusal.ts";
import { LinePicture, type LineState } from "./LinePicture.tsx";
import styles from "./connection.module.css";

/** What has to be answered now. */
type Question = { is: "form" } | { is: "certificate"; step: Extract<SignInStep, { kind: "certificate" }> } | { is: "code"; attempt: string };

type Trouble = { message: string; field?: SignInField | undefined; line: LineState };

const usualRealms: Realm[] = [{ id: "pam", name: "Linux PAM" }, { id: "pve", name: "Proxmox VE" }];

/** As somebody signs in for the first time, or comes back to a server that no longer lets this computer in. */
function formFor(again: Server | undefined): SignIn {
  const at = again?.user.lastIndexOf("@") ?? -1;
  return again && at > 0 ? { address: again.address, user: again.user.slice(0, at), realm: again.user.slice(at + 1), password: "", again: again.id } : { address: "", user: "root", realm: "pam", password: "" };
}

/** The way into a server, as the web page of Proxmox does it: where it is, who is asking, and one button. */
export function ConnectionPage({ again, enter, leave }: { again?: Server | undefined; enter: (server: Server) => void; leave: (() => void) | undefined }) {
  const [form, setForm] = useState<SignIn>(() => formFor(again)), [realms, setRealms] = useState(() => (usualRealms.some(({ id }) => id === form.realm) ? usualRealms : [...usualRealms, { id: form.realm, name: form.realm }]));
  const [question, setQuestion] = useState<Question>({ is: "form" }), [trouble, setTrouble] = useState<Trouble>(), [isWorking, setWorking] = useState(false);
  const turn = useRef(0), code = useRef("");

  const fill = (field: keyof SignIn) => (value: string) => {
    setForm(before => ({ ...before, [field]: value }));
    setTrouble(undefined);
  };

  /** Somebody who gives up does not hear of it any more. */
  async function go(ask: () => Promise<SignInStep>): Promise<void> {
    const own = ++turn.current;
    setWorking(true);
    setTrouble(undefined);
    const step = await ask();
    if (own !== turn.current) return;
    setWorking(false);
    switch (step.kind) {
      case "in":
      case "known": return enter(step.server);
      case "certificate":
        setRealms(step.realms);
        return setQuestion({ is: "certificate", step });
      case "code": return setQuestion({ is: "code", attempt: step.attempt });
      case "flaw":
        if (step.realms) setRealms(step.realms);
        setQuestion({ is: "form" });
        return setTrouble({ message: step.message, field: step.field, line: "resting" });
      case "refused": {
        const { kind } = step.refusal, isAway = kind === "unreachable" || kind === "stranger";
        if (kind !== "signIn" || question.is !== "code") setQuestion({ is: "form" });
        setTrouble(
          kind === "signIn"
            ? question.is === "code" ? { message: "Code refusé.", line: "open" } : { message: "Compte ou mot de passe refusé.", field: "password", line: "open" }
            : { message: explain(step.refusal), field: isAway ? "address" : undefined, line: isAway ? "broken" : "resting" },
        );
      }
    }
  }

  const giveUp = () => {
    turn.current += 1;
    setWorking(false);
  };
  const back = () => {
    giveUp();
    setTrouble(undefined);
    setQuestion({ is: "form" });
  };
  const send = (event: FormEvent) => {
    event.preventDefault();
    if (isWorking) return;
    if (question.is === "form") void go(() => window.trame.signIn(form));
    if (question.is === "code") void go(() => window.trame.confirm(question.attempt, code.current));
  };
  /** Nothing else answers this one in the person's place, not even the Return key that has just sent the form. */
  const trust = (accepted: string) => {
    setForm(before => ({ ...before, accepted }));
    setQuestion({ is: "form" });
    void go(() => window.trame.signIn({ ...form, accepted }));
  };

  const line: LineState = isWorking ? "trying" : trouble ? trouble.line : question.is === "certificate" ? "unsure" : question.is === "code" ? "open" : "resting";
  const caption = question.is === "certificate" ? [question.step.certificate.commonName, question.step.address].filter((name, index, all) => name && all.indexOf(name) === index).join("\u2003") : "";
  return (
    <div className={styles.page}>
      <div className={styles.card}>
        <LinePicture state={line} caption={caption} />
        <form className={styles.form} onSubmit={send}>
          {question.is === "form" && (
            <>
              <h1>{again ? `Revenir sur ${again.name}` : "Connexion à Proxmox"}</h1>
              <Part title="Serveur">
                {id => (
                  <>
                    <Entry id={id} icon={Globe} value={form.address} fill={fill("address")} placeholder="192.168.1.10 ou pve.maison.lan" autoFocus={!form.address} isRefused={trouble?.field === "address"} disabled={isWorking} />
                    {trouble?.field === "address" && <Explanation>{trouble.message}</Explanation>}
                  </>
                )}
              </Part>
              <Part title="Compte">
                {id => (
                  <>
                    <Entry id={id} icon={User} value={form.user} fill={fill("user")} placeholder="root" isRefused={trouble?.field === "user"} disabled={isWorking}>
                      <select aria-label="Royaume" title="Royaume (realm) : là où le compte est tenu." value={form.realm} onChange={event => fill("realm")(event.target.value)} disabled={isWorking}>
                        {realms.map(realm => <option key={realm.id} value={realm.id}>{realm.name}</option>)}
                      </select>
                      <ChevronsUpDown size={12} strokeWidth={2.2} aria-hidden />
                    </Entry>
                    <Entry icon={KeyRound} type="password" aria-label="Mot de passe" title="Il sert à créer le jeton de cet ordinateur, puis il est oublié." value={form.password} fill={fill("password")} placeholder="Mot de passe" autoFocus={!!form.address} isRefused={trouble?.field === "password"} disabled={isWorking} />
                    {trouble && trouble.field !== "address" && <Explanation>{trouble.message}</Explanation>}
                  </>
                )}
              </Part>
              <footer>
                {isWorking ? <Button isWide onClick={giveUp}>Annuler</Button> : <Button isWide weight="primary" type="submit" disabled={!form.address.trim() || !form.user.trim() || !form.password}>Se connecter</Button>}
              </footer>
            </>
          )}
          {question.is === "certificate" && (
            <>
              <h1>Est-ce bien votre serveur&nbsp;?</h1>
              <Part title="Empreinte de son certificat">
                {id => (
                  <output id={id} className={styles.fingerprint} title="Dans Proxmox : votre nœud, Système, Certificats.">
                    {question.step.certificate.fingerprint.split(":").map((pair, index) => <span key={index}>{pair}</span>)}
                  </output>
                )}
              </Part>
              <footer>
                <Button isWide onClick={back}>Retour</Button>
                <Button isWide weight="primary" onClick={() => trust(question.step.certificate.fingerprint)}>Faire confiance</Button>
              </footer>
            </>
          )}
          {question.is === "code" && (
            <>
              <h1>Code à six chiffres</h1>
              <CodeEntry key={question.attempt} change={value => (code.current = value)} isRefused={!!trouble} />
              {trouble && <Explanation>{trouble.message}</Explanation>}
              <footer>
                <Button isWide onClick={back}>Retour</Button>
                <Button isWide weight="primary" type="submit" disabled={isWorking}>Valider</Button>
              </footer>
            </>
          )}
        </form>
      </div>
      {leave && <Button weight="quiet" onClick={leave}>Revenir à mes serveurs</Button>}
    </div>
  );
}

function Part({ title, children }: { title: string; children: (id: string) => ReactNode }) {
  const id = useId();
  return (
    <div className={styles.part}>
      <label htmlFor={id}>{title}</label>
      {children(id)}
    </div>
  );
}

type EntryProps = Omit<InputHTMLAttributes<HTMLInputElement>, "onChange"> & { icon: LucideIcon; fill: (value: string) => void; isRefused?: boolean };

/** A field that is the question itself: a symbol, room to type, and what goes with it at the other end. */
function Entry({ icon: Icon, fill, isRefused = false, children, ...rest }: EntryProps) {
  const input = useRef<HTMLInputElement>(null);
  // Back to the one that was refused.
  useEffect(() => {
    if (isRefused) input.current?.focus();
  }, [isRefused]);
  return (
    <div className={styles.entry}>
      <Icon size={16} strokeWidth={1.9} aria-hidden />
      <input ref={input} type="text" autoComplete="off" spellCheck={false} aria-invalid={isRefused} onChange={event => fill(event.target.value)} {...rest} />
      {children}
    </div>
  );
}

function CodeEntry({ change, isRefused }: { change: (code: string) => void; isRefused: boolean }) {
  const [digits, setDigits] = useState("");
  const fill = (text: string) => {
    const value = text.replace(/\D/g, "").slice(0, 6);
    setDigits(value);
    change(value);
  };
  return <Entry icon={Hash} className={styles.code ?? ""} inputMode="numeric" aria-label="Code à six chiffres" value={digits} fill={fill} autoFocus isRefused={isRefused} />;
}
