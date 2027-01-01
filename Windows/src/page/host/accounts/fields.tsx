import { Eye, EyeOff, Hourglass, Power, SlidersHorizontal } from "lucide-react";
import { useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { ChoiceCards, IconButton, Picker, TextField, Titled, Toggles } from "../../design/controls.tsx";
import type { Machine } from "../../proxmox/cluster.ts";
import type { AccountsDesk } from "./desk.ts";
import { type FirstAccess, hasPlaces } from "./drafts.ts";
import { passwordFlaw } from "./words.ts";

type Term = "never" | "1" | "3" | "12" | "date";
const terms: { value: Term; title: string }[] = [{ value: "never", title: "Toujours" }, { value: "1", title: "Un mois" }, { value: "3", title: "Trois mois" }, { value: "12", title: "Un an" }, { value: "date", title: "Une date" }];
/** `2027-03-03`, as a field for dates writes it. */
const written = (seconds: number) => { const date = new Date(seconds * 1000); return [date.getFullYear(), date.getMonth() + 1, date.getDate()].map(part => String(part).padStart(2, "0")).join("-"); };
/** The last second of that day, here. */
const endOfDay = (text: string) => Math.floor(new Date(`${text}T23:59:59`).getTime() / 1000);

/** Until when somebody can enter. */
export function EndField({ end, set }: { end: number | undefined; set: (end: number | undefined) => void }) {
  const [term, setTerm] = useState<Term>(end === undefined ? "never" : "date");
  const choose = (term: Term) => {
    const date = new Date();
    setTerm(term);
    date.setMonth(date.getMonth() + (term === "date" ? 1 : Number(term) || 0));
    set(term === "never" ? undefined : endOfDay(written(date.getTime() / 1000)));
  };
  return (
    <Titled title="Jusqu’à quand">
      <div style={{ display: "grid", gridTemplateColumns: end === undefined ? "1fr" : "1fr 1fr", gap: 8 }}>
        <Picker label="Jusqu’à quand" value={term} set={choose} choices={terms} width="100%" />
        {end !== undefined && <TextField label="Date" type="date" min={written(Date.now() / 1000)} value={written(end)} set={text => { if (text) { setTerm("date"); set(endOfDay(text)); } }} />}
      </div>
    </Titled>
  );
}

const levels = [["none", "Rien", Hourglass], ["see", "Regarder", Eye], ["use", "Utiliser", Power], ["everything", "Tout", SlidersHorizontal]] as const;
/** What somebody new may do at once. */
export function FirstAccessField({ access, set, machines }: { access: FirstAccess; set: (access: FirstAccess) => void; machines: Machine[] }) {
  const { level, machines: chosen } = access;
  return (
    <Titled title="Ce qu’il pourra faire">
      <ChoiceCards label="Ce qu’il pourra faire" narrowest={110} cards={levels.map(([value, title, Icon]) => ({ value, title, picture: <Icon size={26} strokeWidth={1.5} /> }))} value={level} set={level => set({ ...access, level })} />
      {hasPlaces(access) && <div style={{ display: "flex" }}><Segments label="Où" choices={[{ value: "all", title: level === "see" ? "Tout le serveur" : "Toutes les machines" }, { value: "some", title: "Certaines machines" }]} value={chosen ? "some" : "all"} choose={value => set({ ...access, machines: value === "all" ? undefined : [] })} /></div>}
      {hasPlaces(access) && chosen && <Toggles label="Machines" choices={machines.map(({ id, name }) => ({ value: String(id), title: name }))} values={chosen.map(String)} set={ids => set({ ...access, machines: ids.map(Number) })} />}
    </Titled>
  );
}

/** Typed once, and shown on demand rather than typed twice. */
export function PasswordField({ password, set, placeholder = "" }: { password: string; set: (password: string) => void; placeholder?: string }) {
  const [isShown, show] = useState(false), flaw = passwordFlaw(password);
  return (
    <Titled title="Mot de passe">
      <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) auto", gap: 6 }}>
        <TextField label="Mot de passe" type={isShown ? "text" : "password"} autoComplete="new-password" value={password} set={set} placeholder={placeholder} isRefused={!!flaw} />
        <IconButton icon={isShown ? EyeOff : Eye} label={isShown ? "Cacher" : "Montrer"} onClick={() => show(!isShown)} />
      </div>
      {flaw && <small role="alert" style={{ color: "var(--danger)" }}>{flaw}</small>}
    </Titled>
  );
}

/** What every sheet of the accounts is given. */
export type SheetProps<Draft> = { desk: AccountsDesk; draft: Draft; close: () => void };
export const Remark = ({ children }: { children: string }) => <p style={{ color: "var(--warning)" }}>{children}</p>;
