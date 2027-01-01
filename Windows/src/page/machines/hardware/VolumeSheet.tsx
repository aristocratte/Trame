import { Archive, Folder, FolderCog, Gauge, HardDrive, PencilOff, RefreshCw, Waypoints } from "lucide-react";
import { useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { Advanced, CheckedField, Pair, Titled, Toggles as Values } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { diskStorages, free } from "../../proxmox/cluster.ts";
import { diskIn, disksOf, storageOf } from "../../proxmox/configuration/disks.ts";
import { container, disk } from "../../proxmox/configuration/settings.ts";
import { fileName } from "../../proxmox/volumes.ts";
import { StorageCards } from "../../storages/StorageCards.tsx";
import { useMachine } from "../context.ts";
import { configurationOf } from "../file.ts";
import { useVersion } from "../rows.tsx";
import { SizeField } from "./Choices.tsx";
import { gibibytes, requestIn, scaleOf } from "./drives.ts";
import { PartSwitch, pathFlaw, Toggles } from "./PartRow.tsx";
import { everythingIn, Part, plug } from "./part.ts";

/** `u:1000:100000:1 g:100:100100:50`, or `passthrough` alone. */
const ownersIn = (text: string) => text.split(/[ ;,]+/).filter(Boolean);
const ownersFlaw = (text: string) => {
  const owners = ownersIn(text);
  return !owners.length || owners.join() === "passthrough" || owners.every(owner => /^[ug]:\d+:\d+:[1-9]\d*$/.test(owner)) ? undefined : "Comme u:1000:100000:1, ou passthrough";
};

/** Something that shows up as a folder inside a container: a volume of a storage, or a folder of the server. */
export function VolumeSheet({ purpose, slot, close }: { purpose: "new" | "newFolder" | "change" | "plugBack"; slot?: string | undefined; close: () => void }) {
  const { file, state, cluster, machine } = useMachine(), configuration = configurationOf(state), everything = everythingIn(state), storages = diskStorages(cluster, machine), isAtLeast = useVersion(), isUnprivileged = configuration.get(container.isUnprivileged);
  const [part, setPart] = useState(() => {
    if (purpose === "change" && slot) return new Part(slot, configuration);
    const empty = new Part(everything.freeSlot("mp", 256) ?? "mp0");
    if (purpose === "newFolder") return empty;
    if (purpose === "plugBack") return empty.with(disk.volume, diskIn(configuration, slot ?? "")?.volume ?? "");
    const usual = disksOf(everything).map(storageOf).find(name => storages.some(storage => storage.name === name)) ?? storages[0]?.name ?? "";
    // Proxmox leaves it out of the backups unless told otherwise, and nobody expects that.
    return empty.with(disk.volume, `${usual}:8`).with(disk.isBackedUp, true);
  });
  const volume = part.get(disk.volume), isRoot = part.slot === "rootfs", isFolder = purpose === "newFolder" || volume.startsWith("/");
  /** Apart from the part: an equals sign in the name of a folder would be taken for something else, and half a list of owners means nothing. */
  const [folder, setFolder] = useState(volume.startsWith("/") ? volume : ""), [owners, setOwners] = useState(part.get(disk.ownerMap).join(" "));
  const request = requestIn(volume), storage = storages.find(({ name }) => name === request?.storage), ask = (news: { storage?: string; size?: number }) => { const next = { ...request!, ...news }; setPart(part.with(disk.volume, `${next.storage}:${next.size}`)); };
  // Two volumes cannot show up in the same place.
  const inside = part.get(disk.folder), other = disksOf(everything).find(({ slot, use }) => slot !== part.slot && use.is === "folder" && use.path === inside), insideFlaw = inside && other ? `Déjà pris par ${other.slot}` : pathFlaw(inside), own = { part, set: setPart };

  const lists = part.get(disk.hasAccessLists), fine = (
    <>
      <Toggles>
        <PartSwitch {...own} setting={disk.isReplicated} icon={RefreshCw} title="Dans la réplication" />
        {isFolder
          ? <PartSwitch {...own} setting={disk.isShared} icon={Waypoints} title="Sur tous les nœuds" help={"Shared\u00A0: pour un dossier déjà partagé par ailleurs. Proxmox ne le partage pas lui-même."} />
          : <PartSwitch {...own} setting={disk.hasQuotas} icon={Gauge} title="Quotas par utilisateur" isOff={isUnprivileged} help={isUnprivileged ? "Dans un conteneur privilégié seulement" : "Pas sur un stockage ZFS"} />}
        {!isRoot && isAtLeast("9.1.6") && <PartSwitch {...own} setting={disk.keepsFolderRights} icon={FolderCog} title="Droits du dossier couvert" help={"Keep attributes\u00A0: le volume prend le propriétaire et les droits du dossier qu’il recouvre."} />}
      </Toggles>
      {!isFolder && <Titled title="Droits étendus (ACL)"><div style={{ display: "flex" }}><Segments label="Droits étendus (ACL)" choices={[{ value: "", title: "Selon le stockage" }, { value: "on", title: "Activés" }, { value: "off", title: "Désactivés" }]} value={lists === null ? "" : lists ? "on" : "off"} choose={choice => setPart(part.with(disk.hasAccessLists, choice ? choice === "on" : null))} /></div></Titled>}
      <Titled title="Options de montage"><Values label="Options de montage" choices={["noatime", "lazytime", "nodev", "noexec", "nosuid", "discard"].map(name => ({ value: name, title: name }))} values={part.get(disk.mountOptions)} set={values => setPart(part.with(disk.mountOptions, values))} /></Titled>
      {isAtLeast("9.2") && <Titled title="Propriétaires des fichiers"><CheckedField label="Propriétaires des fichiers" value={owners} set={setOwners} placeholder="u:1000:100000:1" flaw={ownersFlaw(owners)} title={"ID map\u00A0: utilisateur ou groupe, son numéro dans le conteneur, sur le disque, et combien se suivent."} /></Titled>}
    </>
  );
  const title = { new: "Nouveau volume", newFolder: "Dossier du serveur", change: isRoot ? "Options du disque système" : `Options de ${slot}`, plugBack: `Rebrancher ${fileName(volume)}` }[purpose];
  const isReady = isRoot || (!!inside && !insideFlaw && (isFolder ? !!folder && !pathFlaw(folder) : !request || !!storage));
  return (
    <Sheet
      icon={isFolder ? Folder : HardDrive} title={title} confirmation={{ new: "Ajouter", newFolder: "Ajouter", change: "Valider", plugBack: "Rebrancher" }[purpose]} isReady={isReady} width={600} close={close}
      confirm={() => plug(file, (isFolder ? part.with(disk.volume, folder) : part).with(disk.ownerMap, ownersIn(owners)))}
    >
      {request && (
        <>
          <Titled title="Stockage"><StorageCards storages={storages} added={request.size * 1024 ** 3} value={request.storage} set={storage => ask({ storage })} /></Titled>
          <Titled title="Taille"><SizeField size={request.size} set={size => ask({ size })} scale={scaleOf(0, gibibytes(storage?.usage && free(storage.usage)))} storage={request.storage} /></Titled>
        </>
      )}
      {!isRoot && (
        <Pair>
          {isFolder && <Titled title="Sur le serveur"><CheckedField label="Sur le serveur" value={folder} set={setFolder} placeholder="/mnt/media" flaw={pathFlaw(folder)} /></Titled>}
          <Titled title="Dans le conteneur"><CheckedField label="Dans le conteneur" value={inside} set={path => setPart(part.with(disk.folder, path))} placeholder="/srv/data" flaw={insideFlaw} /></Titled>
        </Pair>
      )}
      {/* The system disk has none of the others. */}
      {isRoot ? fine : (
        <>
          <Toggles>
            <PartSwitch {...own} setting={disk.isReadOnly} icon={PencilOff} title="Lecture seule" />
            {!isFolder && <PartSwitch {...own} setting={disk.isBackedUp} icon={Archive} title="Dans les sauvegardes" />}
          </Toggles>
          <Advanced>{fine}</Advanced>
        </>
      )}
    </Sheet>
  );
}
