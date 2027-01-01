import { Disc } from "lucide-react";
import { useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { Titled } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { storagesWithin } from "../../proxmox/cluster.ts";
import { disk } from "../../proxmox/configuration/settings.ts";
import { useMachine } from "../context.ts";
import { configurationOf } from "../file.ts";
import { SlotChoice, VolumeChoices } from "./Choices.tsx";
import { holding } from "./DrivesBlock.tsx";
import { busesForDiscs, movedInto, slotForDisc } from "./drives.ts";
import { everythingIn, Part, plug } from "./part.ts";

/** What is in a CD/DVD drive, whether it is there already or new. @param slot nothing for a new drive */
export function DiscSheet({ slot, close }: { slot: string | undefined; close: () => void }) {
  const { session, cluster, file, state, machine } = useMachine(), everything = everythingIn(state), taken = slot ? everything.withOption(slot, undefined) : everything;
  const [part, setPart] = useState(() => (slot ? new Part(slot, configurationOf(state)) : Part.of(slotForDisc(taken) ?? "ide2", "none,media=cdrom"))), volume = part.get(disk.volume);
  // Whoever opens an empty drive has something to put in it.
  const [source, setSource] = useState<"image" | "cdrom" | "none">(volume === "cdrom" ? "cdrom" : "image"), [image, setImage] = useState(volume.includes(":") ? volume : "");
  return (
    <Sheet icon={Disc} title={slot ? "Lecteur CD/DVD" : "Nouveau lecteur CD/DVD"} confirmation={slot ? "Valider" : "Ajouter"} isReady={source !== "image" || !!image} close={close} confirm={() => plug(file, holding(part, source === "image" ? image : source))}>
      <div style={{ display: "flex" }}><Segments label="Contenu" choices={[{ value: "image", title: "Image ISO" }, { value: "cdrom", title: "Lecteur du serveur" }, { value: "none", title: "Vide" }]} value={source} choose={setSource} /></div>
      {source === "image" && <VolumeChoices link={session.link} node={machine.node} storages={storagesWithin(cluster, machine.node, "iso")} content="iso" absence="Aucune image ISO sur ces stockages" value={image} set={setImage} />}
      {!slot && <Titled title="Emplacement"><SlotChoice taken={taken} slot={part.slot} among={busesForDiscs} set={slot => setPart(movedInto(part, slot))} /></Titled>}
    </Sheet>
  );
}
