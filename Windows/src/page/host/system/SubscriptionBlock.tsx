import { BadgeCheck, Calendar, Key, RotateCw, Tag, Trash2 } from "lucide-react";
import { useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { CheckedField } from "../../design/controls.tsx";
import { fullDay } from "../../design/format.ts";
import { MoreMenu, Sheet } from "../../design/overlays.tsx";
import { Fact, StateText } from "../../design/parts.tsx";
import { checkSubscription, isSubscriptionKey, readingSubscription, removeSubscription, setSubscriptionKey } from "../../proxmox/subscription.ts";
import { DeskBlock, useBlock } from "./block.tsx";
import styles from "./system.module.css";
import { keyFlaw, subscriptionWords } from "./words.ts";

/** What Proxmox is paid for on this host, or nothing. */
export function SubscriptionBlock() {
  const desk = useBlock(readingSubscription), [typed, type] = useState<string>(), save = (key: string) => void desk.send((link, node) => setSubscriptionKey(link, node, key), { title: "Vérification", correct: () => type(key) });
  return (
    <>
      <DeskBlock title="Abonnement" desk={desk} actions={({ key }) => (!key ? <Button onClick={() => type("")}>Entrer une clé</Button> : (
        <MoreMenu label="Autres actions" families={[[
          { title: "Vérifier à nouveau", icon: RotateCw, choose: () => void desk.send(checkSubscription, { title: "Vérification" }) }, { title: "Changer de clé…", icon: Key, choose: () => type("") }, { title: "Retirer la clé", icon: Trash2, choose: () => void desk.send(removeSubscription) },
        ]]} />
      ))}>
        {({ state, product, key, ends, message }) => (
          <dl className={styles.facts}>
            <Fact icon={BadgeCheck} title="État" {...(message ? { help: message } : {})}><StateText {...subscriptionWords[state]} /></Fact>
            {product && <Fact icon={Tag} title="Formule">{product}</Fact>}
            {key && <Fact icon={Key} title="Clé">{key}</Fact>}
            {ends && <Fact icon={Calendar} title="Jusqu’au">{fullDay(Date.parse(ends) / 1000)}</Fact>}
          </dl>
        )}
      </DeskBlock>
      {typed !== undefined && <KeySheet first={typed} close={() => type(undefined)} save={save} />}
    </>
  );
}
function KeySheet({ first, close, save }: { first: string; close: () => void; save: (key: string) => void }) {
  const [key, setKey] = useState(first), wanted = key.trim().toLowerCase();
  return <Sheet icon={Key} title="Clé d’abonnement" confirmation="Enregistrer" isReady={isSubscriptionKey(wanted)} width={460} close={close} confirm={() => save(wanted)}><CheckedField label="Clé" value={key} set={setKey} placeholder="pve1c-0123456789" flaw={keyFlaw(wanted)} /></Sheet>;
}
