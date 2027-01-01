import { ChartLine, ChartNoAxesCombined, Database } from "lucide-react";
import { useState } from "react";
import { Segments } from "../../design/buttons.tsx";
import { Advanced, CheckedField, ChoiceCards, FieldGrid, NumberField, TextField, Titled } from "../../design/controls.tsx";
import { Sheet } from "../../design/overlays.tsx";
import { addMetrics, changeMetrics, type Influx, type MetricKind, newInflux, transports } from "../../proxmox/metrics.ts";
import type { NotificationsDesk } from "./desk.ts";
import { isBlind, isMetricReady, type MetricDraft, metricNameFlaw, metricServerFlaw, metricsOf, usualPort } from "./drafts.ts";

export const metricTitle = (kind: MetricKind): string => (kind.is === "influxdb" ? "InfluxDB" : kind.is === "graphite" ? "Graphite" : kind.type);

/** A database the server sends its figures to. @param taken the names of the others */
export function MetricSheet({ desk, taken, draft: first, close }: { desk: NotificationsDesk; taken: string[]; draft: MetricDraft; close: () => void }) {
  const [draft, setDraft] = useState(first), { origin, kind, token } = draft, set = (news: Partial<MetricDraft>) => setDraft({ ...draft, ...news }), influx = kind.is === "influxdb" ? kind.influx : undefined, edit = (news: Partial<Influx>) => influx && set({ kind: { is: "influxdb", influx: { ...influx, ...news } } }), isHTTP = !!influx && influx.transport !== "udp";
  const entry = (title: string, value: string, set: (text: string) => void, placeholder = "") => <Titled title={title}><TextField label={title} value={value} set={set} placeholder={placeholder} /></Titled>;
  const segments = <Value extends string>(title: string, choices: { value: Value; title: string }[], value: Value, choose: (value: Value) => void) => <Titled title={title}><div style={{ display: "flex" }}><Segments label={title} choices={choices} value={value} choose={choose} /></div></Titled>;
  const confirm = () => void desk.ask(() => (origin ? changeMetrics(desk.link, origin, metricsOf(draft), token) : addMetrics(desk.link, metricsOf(draft), token)), { is: "metrics", draft });
  return (
    <Sheet icon={ChartNoAxesCombined} title={origin ? `Modifier ${origin.id}` : "Envoyer les mesures"} confirmation={origin ? "Enregistrer" : "Ajouter"} isReady={isMetricReady(draft)} width={600} close={close} confirm={confirm}>
      {!origin && <Titled title="Vers"><ChoiceCards label="Vers" value={kind.is} set={is => is !== kind.is && set({ kind: is === "influxdb" ? newInflux() : { is: "graphite", isTCP: false, path: "" }, packetSize: null, patience: null })} cards={[{ value: "influxdb", title: "InfluxDB", picture: <Database size={26} strokeWidth={1.5} /> }, { value: "graphite", title: "Graphite", picture: <ChartLine size={26} strokeWidth={1.5} /> }]} /></Titled>}
      <FieldGrid>
        {!origin && <Titled title="Nom"><CheckedField label="Nom" value={draft.name} set={name => set({ name: name.trim() })} placeholder="maison" flaw={metricNameFlaw(draft, taken)} /></Titled>}
        <Titled title="Serveur"><CheckedField label="Serveur" value={draft.server} set={server => set({ server: server.trim() })} placeholder="influx.lan" flaw={metricServerFlaw(draft.server)} /></Titled>
        <Titled title="Port"><NumberField label="Port" value={draft.port} set={port => set({ port })} min={1} max={65_535} placeholder={String(usualPort(draft))} width="100%" /></Titled>
        {influx && segments("Par", transports.map(name => ({ value: name, title: name.toUpperCase() })), influx.transport, transport => edit({ transport }))}
        {isHTTP && (
          <>
            {entry("Organisation", influx.organisation, organisation => edit({ organisation }), "proxmox")}
            {entry("Base (bucket)", influx.bucket, bucket => edit({ bucket }), "proxmox")}
            <Titled title="Jeton d’accès"><TextField label="Jeton d’accès" type="password" autoComplete="new-password" value={token} set={token => set({ token })} placeholder={origin ? "Inchangé" : "Aucun"} /></Titled>
          </>
        )}
        {kind.is === "graphite" && <>{segments("Par", [{ value: "udp", title: "UDP" }, { value: "tcp", title: "TCP" }], kind.isTCP ? "tcp" : "udp", value => set({ kind: { ...kind, isTCP: value === "tcp" } }))}{entry("Chemin des mesures", kind.path, path => set({ kind: { ...kind, path } }), "proxmox")}</>}
      </FieldGrid>
      <Advanced>
        <FieldGrid>
          {influx?.transport === "https" && segments("Certificat", [{ value: "checked", title: "Vérifié" }, { value: "any", title: "Accepté tel quel" }], influx.checksCertificate ? "checked" : "any", value => edit({ checksCertificate: value === "checked" }))}
          {isHTTP && (
            <>
              {entry("Chemin devant l’API", influx.prefix, prefix => edit({ prefix }), "Aucun")}
              <Titled title="Taille d’un envoi"><NumberField label="Taille d’un envoi" value={influx.requestSize} set={requestSize => edit({ requestSize })} unit="octets" min={1} placeholder="25000000" width="100%" /></Titled>
            </>
          )}
          {isBlind(draft) ? <Titled title="Taille d’un paquet"><NumberField label="Taille d’un paquet" value={draft.packetSize} set={packetSize => set({ packetSize })} unit="octets" min={512} max={65_536} placeholder="1500" width="100%" /></Titled>
            : <Titled title="Attendre au plus"><NumberField label="Attendre au plus" value={draft.patience} set={patience => set({ patience })} unit="s" max={10} placeholder="1" width="100%" /></Titled>}
        </FieldGrid>
      </Advanced>
    </Sheet>
  );
}
