import { Archive } from "lucide-react";
import { useEffect, useState } from "react";
import { Titled } from "../design/controls.tsx";
import { precise } from "../design/format.ts";
import { Sheet } from "../design/overlays.tsx";
import { Explanation } from "../design/parts.tsx";
import { type Reading, reading, valueOf } from "../machines/file.ts";
import type { Cluster, Storage } from "../proxmox/cluster.ts";
import type { Retention } from "../proxmox/retention.ts";
import { prune, pruningBy, type Verdict } from "../proxmox/storages.ts";
import type { Session } from "../servers/session.ts";
import { RetentionField } from "./RetentionField.tsx";
import styles from "./storages.module.css";

const words: Record<Verdict["fate"], string> = { keep: "Gardée", remove: "Supprimée", protected: "Protégée", renamed: "Laissée" };

/** Keeps some of the backups of a storage and deletes the others, once it has been seen which. @param done with what went wrong */
export function PruneSheet({ session, cluster, storage, close, done }: { session: Session; cluster: Cluster; storage: Storage; close: () => void; done: (failure: string | undefined) => void }) {
  const [retention, setRetention] = useState<Retention>({ last: 3 }), [verdicts, setVerdicts] = useState<Reading<Verdict[]>>(), leaving = valueOf(verdicts)?.filter(({ fate }) => fate === "remove").length ?? 0;
  useEffect(() => {
    let isOver = false;
    const timer = setTimeout(() => void reading(() => pruningBy(session.link, storage, retention)).then(answer => !isOver && setVerdicts(answer)), 200);
    return () => { isOver = true; clearTimeout(timer); };
  }, [retention]);
  return (
    <Sheet icon={Archive} title={`Faire le ménage sur ${storage.name}`} confirmation={!leaving ? "Rien à supprimer" : leaving === 1 ? "Supprimer 1 sauvegarde" : `Supprimer ${leaving} sauvegardes`} isReady={leaving > 0} isDangerous width={600} close={close} confirm={() => void session.run(() => prune(session.link, storage, retention)).then(done)}>
      <Titled title="Garder, pour chaque machine"><RetentionField retention={retention} set={setRetention} /></Titled>
      {verdicts && "failure" in verdicts ? <Explanation>{verdicts.failure}</Explanation> : (
        <div className={styles.verdicts}>
          {valueOf(verdicts)?.map(({ volume, machine, createdAt, fate }) => (
            <div key={volume}><b>{machine === undefined ? volume : (cluster.machines.find(({ id }) => id === machine)?.name ?? `Machine ${machine}`)}</b>{createdAt && <span>{precise(createdAt)}</span>}<span data-gone={fate === "remove"}>{words[fate]}</span></div>
          ))}
        </div>
      )}
    </Sheet>
  );
}
