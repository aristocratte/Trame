import { withDe } from "../words/french.ts";
import type { Session } from "./session.ts";

/** What would be lost if the app went now. What a server has started, it finishes without us. */
export const lossesOf = (sessions: Iterable<Session>): string[] => [...sessions].flatMap(session => [
  ...session.consoles.upgrading.map(node => `Les mises à jour ${withDe(node)} s’arrêteront au milieu, si elles ne sont pas finies.`),
  ...session.uploads.all.get().filter(({ failure }) => !failure).map(({ name }) => `${name} n’arrivera pas sur le serveur.`),
  // Its system goes on coming, and nobody asks for the machine afterwards.
  ...session.workshop.state.get().makings.filter(({ isOnlyPlanned }) => isOnlyPlanned).map(making => `${making.state.get().recipe.machine.name} ne sera pas créée.`),
  ...session.edited.map(({ name }) => `Les réglages modifiés ${withDe(name)} ne sont pas appliqués.`),
]);
