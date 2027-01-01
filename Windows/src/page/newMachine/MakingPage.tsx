import { Button } from "../design/buttons.tsx";
import { Gauge } from "../design/Gauge.tsx";
import { Block, Explanation, IconTile, PageHeader } from "../design/parts.tsx";
import { valueOf } from "../machines/file.ts";
import { RefusalNotice } from "../machines/marks.tsx";
import type { Session } from "../servers/session.ts";
import { Page } from "../shell/Page.tsx";
import { useStore } from "../store.ts";
import { useLog } from "../tasks/log.ts";
import { progressIn } from "../tasks/task.ts";
import { LogText } from "../tasks/TaskLog.tsx";
import { withDe } from "../words/french.ts";
import { machineIcon, reference } from "../words/machines.ts";
import { titleOf } from "./systems/known.ts";
import { offerOf } from "./systems/offers.ts";
import type { Making } from "./workshop.ts";

/** A machine that is being made: how far it is, and what the server says of it. Once it is there, its own page takes this place. */
export function MakingPage({ session, making }: { session: Session; making: Making }) {
  const { recipe, stage, tasks, refusal } = useStore(making.state), { machine, source } = recipe, { workshop } = session, isWorking = stage.is === "working" || stage.is === "stopping", lines = valueOf(useLog(session.link, tasks.at(-1), isWorking)), system = source && titleOf(offerOf(source).system), isFetching = stage.is === "working" && stage.step === "fetch";
  const state = stage.is === "working" ? { text: isFetching ? "Téléchargement…" : `${recipe.title}…`, tint: "var(--accent)" } : stage.is === "stopping" ? { text: "Arrêt…", tint: "var(--accent)" } : stage.is === "failed" ? { text: "Échec", tint: "var(--danger)" } : { text: "En attente", tint: "var(--warning)" };
  // To where it was asked for, with all that was filled in.
  const back = <Button onClick={() => workshop.giveUp(making)}>{making.origin.is === "draft" ? "Modifier" : "Annuler"}</Button>;
  return (
    <Page header={
      <PageHeader tile={<IconTile icon={machineIcon(machine)} tint={state.tint} side={42} />} title={machine.name} state={state} facts={[reference(machine), system]}>
        {stage.is === "working" && <Button onClick={() => void workshop.stop(making)}>Arrêter</Button>}
        {stage.is === "failed" && <>{back}{stage.mayPass && <Button weight="primary" onClick={() => void workshop.proceed(making)}>Réessayer</Button>}</>}
        {stage.is === "numberTaken" && <>{back}<Button weight="primary" onClick={() => void workshop.proceed(making)}>{`Continuer avec le ${machine.id}`}</Button></>}
      </PageHeader>
    }>
      {refusal && <RefusalNotice dismiss={() => making.learn({ refusal: undefined })}>{refusal}</RefusalNotice>}
      <Block title={isFetching ? `Téléchargement${system ? ` ${withDe(system)}` : ""}` : recipe.title}>
        {isWorking && <Gauge reading={progressIn(lines ?? []) ?? "working"} color="var(--accent)" height={22} />}
        {stage.is === "failed" && <Explanation>{stage.reason}</Explanation>}
        {stage.is === "numberTaken" && <Explanation>{`${stage.by} vient de prendre le numéro ${stage.number}.`}</Explanation>}
        {lines && lines.length > 0 && <LogText lines={lines} />}
      </Block>
    </Page>
  );
}
