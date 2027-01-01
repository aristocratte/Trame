import { ArrowDown, BookMarked, Search } from "lucide-react";
import { useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { TextField } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { Empty, Explanation } from "../../design/parts.tsx";
import { ranked } from "../../design/search.ts";
import styles from "../newMachine.module.css";
import { allUses, uses } from "./applications.ts";
import { rankOf } from "./distributions.ts";
import { byAge, monthOf, nuanceOf, titleOf, versionOf } from "./known.ts";
import { allOf, explanationOf, isStored, type Offer, type Shelf } from "./offers.ts";

/** A system on one line, to press. @param detail what it is for, or its file @param isFirst what Return would choose */
export const OfferLine = ({ offer, detail, note, isChosen = false, isFirst = false, choose }: { offer: Offer; detail: string; note?: string | undefined; isChosen?: boolean; isFirst?: boolean; choose: () => void }) => {
  const title = titleOf(offer.system);
  return (
    <button type="button" aria-pressed={isChosen} data-first={isFirst} title={explanationOf(offer)} className={styles.line} style={{ width: "calc(100% + 16px)" }} onClick={choose}>
      <b>{title}</b>
      {/* One that nobody knows is only a file. */}
      {detail !== title && <span>{detail}</span>}
      {note ? <small>{note}</small> : !isStored(offer) && <ArrowDown size={13} strokeWidth={2.2} aria-hidden />}
    </button>
  );
};

/** Everything a container can start from: plain systems, and applications ready to use. One press chooses and closes. @param obstacle why there is nothing to fetch @param chosen where the one in use is */
export function CatalogueSheet({ shelf, obstacle, chosen, close, choose }: { shelf: Shelf; obstacle: string | undefined; chosen?: string | undefined; close: () => void; choose: (offer: Offer) => void }) {
  const [query, setQuery] = useState(""), [wanted, setWanted] = useState<"systems" | "applications">("systems"), isSearching = !!query.trim();
  const offersIn = (isApplication: boolean) => {
    const offers = allOf(shelf).filter(({ system }) => !!system.application === isApplication);
    // The best known always come in the same order.
    return isSearching ? ranked(offers, query, ({ system, words }) => ({ title: titleOf(system), name: system.application?.purpose ?? "", keywords: `${system.application ? uses[system.application.use].title : ""} ${words}` })) : offers.sort((a, b) => rankOf(a.system.name) - rankOf(b.system.name) || a.system.name.localeCompare(b.system.name, "fr"));
  };
  const systems = offersIn(false), applications = offersIn(true);
  // Whatever is typed is looked for everywhere: nobody has to know on which side it is.
  const part = wanted === "systems" && !systems.length && applications.length ? "applications" : wanted === "applications" && !applications.length && systems.length ? "systems" : wanted, [best] = part === "systems" ? systems : applications, first = isSearching ? best?.id : undefined;
  const take = (offer: Offer) => { close(); choose(offer); };
  return (
    <Sheet icon={BookMarked} title="Catalogue" width={660} close={close} aside={<Segments label="Genre" choices={[{ value: "systems", title: "Systèmes" }, { value: "applications", title: "Applications" }]} value={part} choose={setWanted} />}>
      <TextField label="Rechercher dans le catalogue" value={query} set={setQuery} placeholder="Debian, WordPress, wiki, VPN…" autoFocus onKeyDown={event => { if (event.key !== "Enter") return; event.preventDefault(); if (isSearching && best) take(best); }} />
      {obstacle && <Explanation>{obstacle}</Explanation>}
      <div className={styles.catalogue}>
        {isSearching && !systems.length && !applications.length && <Empty icon={Search} text="Rien de ce nom dans le catalogue" />}
        {part === "systems" ? <Versions offers={systems} chosen={chosen} first={first} choose={take} /> : isSearching ? applications.map(offer => <OfferLine key={offer.id} offer={offer} detail={offer.system.application?.purpose ?? offer.words} note={isStored(offer) ? "Sur le serveur" : undefined} isChosen={offer.id === chosen} isFirst={offer.id === first} choose={() => take(offer)} />) : <Applications offers={applications} chosen={chosen} choose={take} />}
      </div>
    </Sheet>
  );
}

/** One line for each system, with its versions to press. */
function Versions({ offers, chosen, first, choose }: { offers: Offer[]; chosen: string | undefined; first: string | undefined; choose: (offer: Offer) => void }) {
  return [...Map.groupBy(offers, ({ system }) => system.name)].map(([name, versions]) => {
    const systems = versions.map(({ system }) => system), textOf = ({ system }: Offer) => {
      const version = versionOf(system), nuance = nuanceOf(system, systems);
      // `13.6` says it all, `Bureau` does not.
      return !version ? (monthOf(system) ?? system.edition ?? "Choisir") : !nuance ? version : nuance.startsWith(version) ? nuance : `${version} ${nuance}`;
    };
    return (
      <div key={name} className={styles.versions}>
        <b>{name}</b>
        <div>{versions.toSorted((a, b) => byAge(b.system, a.system)).map(offer => <button key={offer.id} type="button" aria-pressed={offer.id === chosen} data-first={offer.id === first} title={explanationOf(offer)} onClick={() => choose(offer)}>{textOf(offer)}{!isStored(offer) && <ArrowDown size={12} strokeWidth={2.4} aria-hidden />}</button>)}</div>
      </div>
    );
  });
}

/** Applications by what they are for, each on one line. Those the server has already come first. */
function Applications({ offers, chosen, choose }: { offers: Offer[]; chosen: string | undefined; choose: (offer: Offer) => void }) {
  const sorted = offers.toSorted((a, b) => a.system.name.localeCompare(b.system.name, "fr", { numeric: true })), groups = [{ title: "Sur le serveur", offers: sorted.filter(isStored) }, ...allUses.map(use => ({ title: uses[use].title, offers: sorted.filter(offer => !isStored(offer) && offer.system.application?.use === use) }))].filter(({ offers }) => offers.length);
  return groups.flatMap(({ title, offers }) => [<h3 key={title}>{title}</h3>, ...offers.map(offer => <OfferLine key={offer.id} offer={offer} detail={offer.system.application?.purpose ?? offer.words} isChosen={offer.id === chosen} choose={() => choose(offer)} />)]);
}
