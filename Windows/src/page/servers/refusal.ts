import type { Refusal } from "../../bridge.ts";

/** In the words of Proxmox when it has some. */
export function explain(refusal: Refusal): string {
  switch (refusal.kind) {
    case "unreachable": return `Le serveur ne répond pas. ${refusal.message}`;
    case "certificate": return "Le certificat du serveur a changé. Rien ne lui a été envoyé.";
    case "stranger": return "Cette adresse n’est pas un serveur Proxmox VE.";
    case "signIn": return "Identifiants refusés.";
    case "forbidden": return `Droit manquant\u00A0: ${refusal.message}`;
    case "rootOnly": return `Proxmox le réserve à root, avec son mot de passe\u00A0: ${refusal.message}`;
    case "rejected": return refusal.message;
  }
}

/** Next to the name of a server that was there a moment ago. */
export const inAWord = (refusal: Refusal): string => (refusal.kind === "unreachable" ? "Ne répond pas" : refusal.kind === "signIn" ? "À reconnecter" : refusal.kind === "certificate" ? "Certificat différent" : "Erreur de lecture");

/** Nothing will do but the password, once more. */
export const wantsSignIn = ({ kind }: Refusal): boolean => kind === "signIn" || kind === "certificate";
