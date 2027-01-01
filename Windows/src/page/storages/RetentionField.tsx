import { NumberField } from "../design/controls.tsx";
import { keepsAll, type KeptSpan, type Retention, spans } from "../proxmox/retention.ts";
import styles from "./storages.module.css";

const titles: Record<KeptSpan, string> = { last: "Dernières", hourly: "Heures", daily: "Jours", weekly: "Semaines", monthly: "Mois", yearly: "Années" };

/** How many backups of a machine stay. @param retention nothing to leave it to the storage @param outlook what that comes to, when somebody can tell */
export const RetentionField = ({ retention: told, set, outlook }: { retention: Retention | undefined; set: (retention: Retention) => void; outlook?: { text: string; isTight: boolean } | undefined }) => {
  const retention = told ?? {}, words = !told ? { text: "Ce que prévoit le stockage", isTight: false } : keepsAll(retention) ? { text: "Aucune n’est jamais supprimée\u00A0: le stockage finira par se remplir", isTight: true } : outlook;
  return (
    <div className={styles.retention}>
      <div>{spans.map(span => <label key={span}><span>{titles[span]}</span><NumberField label={titles[span]} value={retention[span] ?? null} set={count => { const { [span]: _, ...others } = retention; set(count ? { ...others, [span]: count } : others); }} max={999} placeholder="0" width="100%" /></label>)}</div>
      {words && <p data-tight={words.isTight}>{words.text}</p>}
    </div>
  );
};
