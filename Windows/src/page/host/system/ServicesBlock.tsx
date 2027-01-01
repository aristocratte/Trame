import { Play, RotateCw, Square, TextAlignStart } from "lucide-react";
import { useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { Anchored, MoreMenu, type Question, QuestionPopover } from "../../design/overlays.tsx";
import { ListRow } from "../../design/parts.tsx";
import { giveService, isEssential, isRunning, type Service, type ServiceOrder } from "../../proxmox/services.ts";
import { withDe } from "../../words/french.ts";
import { type BlockDesk, DeskBlock } from "./block.tsx";
import styles from "./system.module.css";
import { byConcern, isNeedless, serviceStatus, serviceWords } from "./words.ts";

/** What runs in the background of a host, in the words of what it is for. Nothing stops before what will be lost has been said. @param count how many servers there are */
export const ServicesBlock = ({ desk, count, showJournal }: { desk: BlockDesk<Service[]>; count: number; showJournal: (service: string) => void }) => (
  <DeskBlock title="Services" desk={desk}>{services => <div className={styles.services} inert={!!desk.work}>{byConcern(services, count).map(service => <ServiceRow key={service.id} desk={desk} service={service} isIdle={isNeedless(service, count)} showJournal={() => showJournal(service.id)} />)}</div>}</DeskBlock>
);

function ServiceRow({ desk, service, isIdle, showJournal }: { desk: BlockDesk<Service[]>; service: Service; isIdle: boolean; showJournal: () => void }) {
  const [question, ask] = useState<Question>(), { id, state } = service, { title, icon, loss } = serviceWords(service), { text, tint } = serviceStatus(service), isVital = isEssential(service);
  const give = (order: ServiceOrder) => void desk.send((link, node) => giveService(link, node, id, order), { title: `${{ start: "Démarrage", stop: "Arrêt", restart: "Redémarrage", reload: "Redémarrage" }[order]} ${withDe(id)}` });
  const orders = isRunning(service) ? [
    // Those that hold the door open start anew without letting go of anyone.
    { title: "Redémarrer", icon: RotateCw, choose: () => give(isVital ? "reload" : "restart") },
    { title: "Arrêter…", icon: Square, isOff: isVital, help: isVital ? "Trame et l’interface web passent par lui" : undefined, choose: () => ask({ text: `Arrêter ${id}\u00A0?`, consequence: loss, confirmation: "Arrêter", perform: () => give("stop") }) },
  ] : [{ title: "Démarrer", icon: Play, choose: () => give("start") }];
  return (
    <ListRow icon={icon} {...(tint && !isIdle ? { tint } : {})} title={title} detail={`${id}\u2003${isIdle ? "Inutile à un serveur seul" : text}`}>
      {state === "failed" && <Button onClick={() => give("restart")}>Relancer</Button>}
      <Anchored>
        {(anchor, hook) => (
          <span style={hook}>
            <MoreMenu label="Autres actions" isFilled={false} families={[[{ title: "Voir son journal", icon: TextAlignStart, choose: showJournal }], orders]} />
            <QuestionPopover anchor={anchor} question={question} close={() => ask(undefined)} />
          </span>
        )}
      </Anchored>
    </ListRow>
  );
}
