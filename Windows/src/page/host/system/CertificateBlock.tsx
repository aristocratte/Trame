import { ArrowUpFromLine, BadgeCheck, Calendar, CircleX, Globe, KeyRound, Mail, RotateCw, Trash2, Undo2, UserX } from "lucide-react";
import { useState } from "react";
import { Button } from "../../design/buttons.tsx";
import { fullDay } from "../../design/format.ts";
import { Anchored, MoreMenu, type Question, QuestionPopover } from "../../design/overlays.tsx";
import { Fact, StateText } from "../../design/parts.tsx";
import {
  changeContact, closeCertificateAccount, installCertificate, isOwn, openCertificateAccount, orderCertificate, type Proof, readingCertificateAccounts, readingCertificates, readingOrder, readingProofs, removeCertificate, removeProof, renewCertificate, revokeCertificate, saveProof, shownCertificate, writeOrder,
} from "../../proxmox/certificates.ts";
import { attempt, type Link, Unread } from "../../servers/link.ts";
import { useHost } from "../host.ts";
import { DeskBlock, useBlock } from "./block.tsx";
import { ContactSheet, OrderSheet, OwnCertificateSheet, ProofSheet } from "./certificateSheets.tsx";
import { leftOf, named, type Plan, planFrom, type Standing } from "./order.ts";
import styles from "./system.module.css";

type Opened = { is: "own"; chain: string; key: string } | { is: "order"; plan: Plan } | { is: "contact"; account: string } | { is: "proof"; proof: Proof };
/** The last two only serve to order one: whoever may not see them still sees the certificate. */
async function readingStanding(link: Link, node: string): Promise<Standing> {
  const [certificates, order, accounts, proofs] = await Promise.all([readingCertificates(link, node), readingOrder(link, node), attempt(() => readingCertificateAccounts(link)), attempt(() => readingProofs(link))]);
  return { certificates, order, accounts: "value" in accounts ? accounts.value : [], proofs: "value" in proofs ? proofs.value : [] };
}
/** One that is renewed by itself has been for a month when it comes this close. */
const tintOf = (ends: number) => { const left = ends - Date.now() / 1000; return left < 0 ? "var(--danger)" : left < 14 * 86_400 ? "var(--warning)" : "var(--good)"; };

/** The certificate visitors get, and how to get a better one. */
export function CertificateBlock() {
  const { session, node } = useHost(), desk = useBlock(readingStanding), [sheet, open] = useState<Opened>(), [question, ask] = useState<Question>(), { value: standing, send } = desk, close = () => open(undefined);
  /** Everything the order needs is made on the way. */
  const order = (typed: Plan) => {
    const plan = named(typed, standing?.proofs ?? []), { request } = plan;
    void send(async (link, node) => {
      if (request) {
        const failure = await session.run(() => openCertificateAccount(link, request));
        if (failure) throw new Unread({ kind: "rejected", message: failure });
      }
      for (const proof of plan.drafts) await saveProof(link, proof, true);
      await writeOrder(link, node, plan.order);
      return orderCertificate(link, node);
    }, { title: "Commande du certificat", correct: () => void attempt(() => readingStanding(session.link, node)).then(now => open({ is: "order", plan: "value" in now ? leftOf(plan, now.value) : plan })) });
  };
  const back = "Les navigateurs préviendront à nouveau, et Trame demandera de reconnaître le certificat de Proxmox.";
  const menu = ({ certificates, order, accounts, proofs }: Standing) => {
    const hasOwn = certificates.some(isOwn);
    return [
      [
        { title: "Mettre le mien…", icon: ArrowUpFromLine, choose: () => open({ is: "own", chain: "", key: "" }) },
        ...(hasOwn && order.domains.length ? [
          { title: "Renouveler maintenant…", icon: RotateCw, choose: () => ask({ text: "Renouveler le certificat\u00A0?", consequence: "Proxmox le fait de lui-même un mois avant la fin. Trame demandera de reconnaître le nouveau.", confirmation: "Renouveler", isHarmless: true, perform: () => void send(renewCertificate, { title: "Renouvellement du certificat" }) }) },
          { title: "Révoquer…", icon: CircleX, choose: () => ask({ text: "Révoquer le certificat\u00A0?", consequence: `Il ne vaudra plus rien, nulle part. ${back}`, confirmation: "Révoquer", perform: () => void send(revokeCertificate, { title: "Révocation du certificat" }) }) },
        ] : []),
        { title: "Revenir à celui de Proxmox…", icon: Undo2, isOff: !hasOwn, help: hasOwn ? undefined : "C’est déjà le cas", choose: () => ask({ text: "Revenir au certificat de Proxmox\u00A0?", consequence: back, confirmation: "Revenir", perform: () => void send(removeCertificate) }) },
      ],
      accounts.flatMap(account => [
        { title: `Compte ${account}, son adresse…`, icon: Mail, choose: () => open({ is: "contact", account }) },
        { title: `Compte ${account}, le fermer…`, icon: UserX, choose: () => ask({ text: `Fermer le compte ${account}\u00A0?`, consequence: "L’autorité l’oublie pour de bon. Les certificats qu’il a obtenus ne se renouvelleront plus.", confirmation: "Fermer", perform: () => void send(link => closeCertificateAccount(link, account), { title: "Fermeture du compte" }) }) },
      ]),
      proofs.filter(({ provider }) => provider).flatMap(proof => [
        { title: `Accès au DNS ${proof.id}…`, icon: KeyRound, choose: () => open({ is: "proof", proof }) },
        { title: `Supprimer l’accès ${proof.id}…`, icon: Trash2, choose: () => ask({ text: `Supprimer l’accès au DNS ${proof.id}\u00A0?`, consequence: "Les domaines qu’il prouve ne pourront plus être renouvelés.", confirmation: "Supprimer", perform: () => void send(link => removeProof(link, proof.id)) }) },
      ]),
    ];
  };
  return (
    <>
      <DeskBlock title="Certificat" desk={desk} actions={standing => (
        <>
          <Button onClick={() => open({ is: "order", plan: planFrom(standing) })}>Let’s Encrypt</Button>
          <Anchored>{(anchor, hook) => <span style={hook}><MoreMenu label="Autres actions" families={menu(standing)} /><QuestionPopover anchor={anchor} question={question} close={() => ask(undefined)} /></span>}</Anchored>
        </>
      )}>
        {({ certificates }) => {
          const shown = shownCertificate(certificates);
          return shown && (
            <dl className={styles.facts}>
              <Fact icon={Globe} title="Pour" help={shown.names.join("\n")}>{shown.subject}</Fact>
              <Fact icon={BadgeCheck} title="Garanti par" {...(isOwn(shown) ? {} : { help: "Les navigateurs ne le connaissent pas, et préviennent" })}>{isOwn(shown) ? shown.issuer : "Proxmox lui-même"}</Fact>
              <Fact icon={Calendar} title="Jusqu’au"><StateText text={fullDay(shown.ends)} tint={tintOf(shown.ends)} /></Fact>
            </dl>
          );
        }}
      </DeskBlock>
      {sheet?.is === "own" && <OwnCertificateSheet chain={sheet.chain} privateKey={sheet.key} canKeepKey={!!standing?.certificates.some(isOwn)} close={close} install={(chain, key) => void send((link, node) => installCertificate(link, node, chain, key), { correct: () => open({ is: "own", chain, key }) })} />}
      {sheet?.is === "order" && <OrderSheet plan={sheet.plan} accounts={standing?.accounts ?? []} proofs={standing?.proofs ?? []} close={close} send={order} />}
      {sheet?.is === "contact" && <ContactSheet account={sheet.account} close={close} change={contact => void send(link => changeContact(link, sheet.account, contact), { title: "Modification du compte" })} />}
      {sheet?.is === "proof" && <ProofSheet proof={sheet.proof} close={close} save={proof => void send(link => saveProof(link, proof, false), { correct: () => open({ is: "proof", proof }) })} />}
    </>
  );
}
