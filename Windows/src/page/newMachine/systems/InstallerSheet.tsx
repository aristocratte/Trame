import { Disc, HardDrive } from "lucide-react";
import { useEffect, useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { CheckedField, Titled } from "../../design/controls.tsx";
import { amount } from "../../design/format.ts";
import { Gauge } from "../../design/Gauge.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { Empty, Explanation, IconTile } from "../../design/parts.tsx";
import { type Reading, valueOf } from "../../machines/file.ts";
import { free, roomiest, type Storage } from "../../proxmox/cluster.ts";
import { askRemote, type RemoteFile } from "../../proxmox/storages.ts";
import { fileName } from "../../proxmox/volumes.ts";
import type { Link } from "../../servers/link.ts";
import { StorageCards } from "../../storages/StorageCards.tsx";
import styles from "../newMachine.module.css";
import { addressFlaw, installerAddress, readInstaller } from "./address.ts";
import { OfferLine } from "./CatalogueSheet.tsx";
import { titleOf } from "./known.ts";
import { isStored, type Offer, offerIcon, offerOfInstaller } from "./offers.ts";

/** An installer the host does not have yet, from its address, or one that has no card. @param storages those that take installers @param others those of the stored ones that have no card on the page @param canBeEmpty a machine may start from nothing. A storage has no use for that. */
export function InstallerSheet({ link, host, storages, stored, others = [], canBeEmpty = false, close, choose }: { link: Link; host: string; storages: Storage[]; stored: Offer[]; others?: Offer[]; canBeEmpty?: boolean; close: () => void; choose: (offer: Offer | undefined) => void }) {
  const [typed, setTyped] = useState(""), [found, setFound] = useState<Reading<RemoteFile> | "asking">(), [storage, setStorage] = useState(roomiest(storages)?.name ?? ""), address = installerAddress(typed), file = found === "asking" ? undefined : valueOf(found), place = storages.find(({ name }) => name === storage);
  // The one the server has already, wherever it is, rather than a second one.
  const offer = file && place && (stored.find(({ id }) => fileName(id) === file.name) ?? offerOfInstaller(file, place)), room = place?.usage ? free(place.usage) : 0, missing = offer && !isStored(offer) && offer.size !== undefined && room < offer.size ? offer.size - room : 0;
  useEffect(() => {
    setFound(undefined);
    if (!address) return;
    let isOver = false;
    // As soon as the typing stops.
    const timer = setTimeout(() => {
      setFound("asking");
      void readInstaller(address, address => askRemote(link, host, address)).then(answer => !isOver && setFound(answer));
    }, 500);
    return () => { isOver = true; clearTimeout(timer); };
  }, [address, link, host]);
  const take = (offer: Offer | undefined) => { close(); choose(offer); };
  return (
    <Sheet icon={Disc} title="Autre installeur" confirmation="Choisir" isReady={!!offer && !missing} width={600} close={close} confirm={() => offer && choose(offer)} aside={canBeEmpty && <Button weight="quiet" style={{ marginLeft: -12 }} onClick={() => take(undefined)}>Sans installeur</Button>}>
      {!storages.length ? <Empty icon={HardDrive} text={`Aucun stockage de ${host} n’accepte d’images ISO`} /> : (
        <>
          <Titled title="Adresse du fichier">
            <CheckedField label="Adresse du fichier" value={typed} set={setTyped} placeholder="https://…/debian-13.6.0-amd64-netinst.iso" flaw={addressFlaw(typed)} autoFocus />
            {found === "asking" && <div style={{ padding: "18px 0" }}><Gauge reading="working" color="var(--accent)" /></div>}
            {found && found !== "asking" && "failure" in found && <Explanation>{found.failure}</Explanation>}
            {offer && (
              <div className={styles.found}>
                <IconTile icon={offerIcon(offer)} tint="var(--accent)" />
                <span><b>{titleOf(offer.system)}</b>{fileName(offer.id) !== titleOf(offer.system) && <small>{fileName(offer.id)}</small>}</span>
                <span>{isStored(offer) ? "Déjà sur le serveur" : offer.size === undefined ? "Taille inconnue" : amount(offer.size)}</span>
              </div>
            )}
            {missing > 0 && <Explanation>{`Il manque ${amount(missing)} sur ${storage}`}</Explanation>}
          </Titled>
          {offer && !isStored(offer) && storages.length > 1 && <Titled title="Stockage"><StorageCards storages={storages} added={offer.size} value={storage} set={setStorage} /></Titled>}
          {!typed && others.length > 0 && <Titled title="Sur le serveur"><div>{others.map(offer => <OfferLine key={offer.id} offer={offer} detail={fileName(offer.id)} note={offer.size === undefined ? undefined : amount(offer.size)} choose={() => take(offer)} />)}</div></Titled>}
        </>
      )}
    </Sheet>
  );
}
