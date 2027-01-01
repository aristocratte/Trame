import { NumberField } from "../design/controls.tsx";
import { keepsAll, type KeptSpan, type Retention, spans } from "../proxmox/retention.ts";
import styles from "./storages.module.css";

const titles: Record<KeptSpan, string> = { last: "Dernières", hourly: "Heures", daily: "Jours", weekly: "Semaines", monthly: "Mois", yearly: "Années" };

/** How many backups of a machine stay. @param outlook what that comes to, when somebody can tell */
export const RetentionField = ({ retention, set, outlook }: { retention: Retention; set: (retention: Retention) => void; outlook?: { text: string; isTight: boolean } | undefined }) => {
  const told = keepsAll(retention) ? { text: "Aucune n’est jamais supprimée\u00A0: le stockage finira par se remplir", isTight: true } : outlook;
  return (
    <div className={styles.retention}>
      <div>{spans.map(span => <label key={span}><span>{titles[span]}</span><NumberField label={titles[span]} value={retention[span] ?? null} set={count => { const { [span]: _, ...others } = retention; set(count ? { ...others, [span]: count } : others); }} max={999} placeholder="0" width="100%" /></label>)}</div>
      {told && <p data-tight={told.isTight}>{told.text}</p>}
    </div>
  );
};
