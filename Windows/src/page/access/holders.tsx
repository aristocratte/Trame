import { ChevronRight, Key, UserPlus, Users } from "lucide-react";
import { type ReactNode, useState } from "react";
import { Button } from "../design/buttons.tsx";
import { TextField } from "../design/controls.tsx";
import { Gauge } from "../design/Gauge.tsx";
import { Empty, IconTile } from "../design/parts.tsx";
import { accountOf, type Holder, keyOf, type Role } from "../proxmox/accounts.ts";
import styles from "./access.module.css";
import { type Meaning, meaningOf, usefulRoles } from "./meaning.ts";
import { areasAt } from "./places.ts";

/** `camille@pve`, `famille`, `sauvegarde` */
export const holderTitle = ({ is, name }: Holder): string => (is === "token" ? name.split("!").at(-1)! : name);
/** What kind of holder it is, for somebody who does not know how Proxmox names them. */
export function holderDetail(holder: Holder): string {
  if (holder.is === "group") return "Groupe";
  if (holder.is === "token") return `Jeton d’API de ${accountOf(holder)}`;
  const realm = holder.name.split("@").at(-1);
  return { pam: "Compte Linux du serveur", pve: "Compte Proxmox" }[realm ?? ""] ?? `Compte de ${realm}`;
}
/** Two letters of the name. Nothing for what is not a person. */
function initialsOf({ is, name }: Holder): string | undefined {
  if (is !== "user") return undefined;
  const account = name.includes("@") ? name.slice(0, name.lastIndexOf("@")) : name, words = account.split(/[^\p{L}\p{N}]+/u).filter(Boolean);
  return (words.length > 1 ? words[0]!.charAt(0) + words[1]!.charAt(0) : account.slice(0, 2)).toUpperCase();
}
/** Who somebody is, in a square: initials for a person, a symbol for the rest. */
export const HolderTile = ({ holder }: { holder: Holder }) => {
  const initials = initialsOf(holder);
  return initials ? <span aria-hidden className={styles.initials}>{initials}</span> : <IconTile icon={holder.is === "group" ? Users : Key} />;
};

/** How much a role allows, in twelve strokes. Only what allows everything fills it. */
export const PowerGauge = ({ share }: { share: number }) => <Gauge reading={share < 1 ? Math.min(share, 11 / 12) : 1} color="var(--accent)" />;

type AccessRowProps = {
  holder: Holder;
  /** Who it is, when that says more than its name for Proxmox and its kind. */
  name?: string | undefined; about?: string | undefined;
  /** What it can do. */
  meaning: { title: string; detail?: string | undefined; share?: number };
  /** As Proxmox calls it, next to the plain words. */
  role?: string | undefined;
  /** Where it comes from, when it is not from here: that is where it changes. */
  origin?: string | undefined;
  /** Whether it belongs to the one above it. */
  isBelow?: boolean;
  children?: ReactNode;
};
/** Somebody, what they can do, and what can be changed about it. */
export const AccessRow = ({ holder, name, about, meaning, role, origin, isBelow, children }: AccessRowProps) => (
  <div className={`${styles.row} ${isBelow ? styles.below : ""}`}>
    <HolderTile holder={holder} />
    <span className={styles.words} title={holder.name}><b>{name ?? holderTitle(holder)}</b><small>{about ?? holderDetail(holder)}</small></span>
    <PowerGauge share={meaning.share ?? 0} />
    <span className={styles.words} title={meaning.detail}><b>{meaning.title}{role && <small>{role}</small>}</b>{meaning.detail && <small>{meaning.detail}</small>}</span>
    <div>{origin && <small style={{ color: "var(--secondary)" }}>{origin}</small>}{children}</div>
  </div>
);

const plain = (text: string) => text.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();
/** Everybody a role can be given to. */
export function HolderChoice({ holders, choose }: { holders: Holder[]; choose: (holder: Holder) => void }) {
  const [query, setQuery] = useState(""), found = holders.filter(({ name }) => plain(name).includes(plain(query)));
  if (!holders.length) return <Empty icon={UserPlus} text="Personne d’autre n’a de compte sur ce serveur" />;
  return (
    <>
      {holders.length > 8 && <TextField label="Rechercher" value={query} set={setQuery} placeholder="Rechercher" autoFocus />}
      {([["user", "Personnes"], ["group", "Groupes"], ["token", "Jetons d’API"]] as const).map(([kind, title]) => {
        const members = found.filter(({ is }) => is === kind);
        return members.length > 0 && (
          <div key={kind} className={styles.family}>
            <h3>{title}</h3>
            {members.map(holder => (
              <button key={keyOf(holder)} type="button" className={styles.holder} title={holder.name} onClick={() => choose(holder)}>
                <HolderTile holder={holder} />
                <span className={styles.words}><b>{holderTitle(holder)}</b><small>{holderDetail(holder)}</small></span>
                <ChevronRight size={15} aria-hidden />
              </button>
            ))}
          </div>
        );
      })}
    </>
  );
}

/** The roles by what they allow, from the least to the most. @param taken given already: once is enough */
export function RoleChoice({ roles, taken = [], path, value, set }: { roles: Role[]; taken?: string[]; path: string; value: string | undefined; set: (role: string) => void }) {
  const [showsOthers, setShowsOthers] = useState(false), offered = usefulRoles(roles, path), free = (those: Role[]) => those.filter(({ name }) => !taken.includes(name)), others = free(offered.others);
  // One that is chosen is always in sight.
  const areOthersShown = showsOthers || others.some(({ name }) => name === value), line = (role: Role) => <RoleLine key={role.name} name={role.name} meaning={meaningOf(role, roles, path)} isChosen={role.name === value} choose={() => set(role.name)} />;
  return (
    <div role="radiogroup" aria-label="Rôle" className={styles.list}>
      {free(offered.main).map(line)}
      {areOthersShown ? others.map(line) : others.length > 0 && <div><Button weight="quiet" style={{ marginLeft: -12 }} onClick={() => setShowsOthers(true)}>{areasAt(path).length === 1 ? "Autres rôles, équivalents ici" : "Autres rôles"}</Button></div>}
    </div>
  );
}
const RoleLine = ({ name, meaning, isChosen, choose }: { name: string; meaning: Meaning; isChosen: boolean; choose: () => void }) => (
  <button type="button" role="radio" aria-checked={isChosen} className={styles.role} onClick={choose}>
    <PowerGauge share={meaning.share} />
    {/* All of it: this is what is being decided. */}
    <span><b>{meaning.title}</b><small>{meaning.detail}</small></span>
    <small>{name}</small>
  </button>
);
