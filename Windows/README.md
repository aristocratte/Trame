# Trame pour Windows

La même app que celle du Mac, réécrite en TypeScript : React pour les pages, Electron pour la fenêtre. Le style suit `../DESIGN.md`, les couleurs et les mesures viennent de `../App/DesignSystem`. La page ne parle au reste que par `src/bridge.ts` : une version web n’aura que ce lien à fournir.

```bash
node --run start   # construire et ouvrir
node --run test    # les tests, contre un Proxmox rejoué sur cet ordinateur
node --run check   # les types
```

| Dossier | Ce qu’il contient |
| --- | --- |
| `src/bridge.ts` | Ce que la page peut demander. Un mot de passe n’y passe que dans un sens, le secret d’un jeton jamais. |
| `src/main` | La fenêtre, la connexion, les serveurs gardés. Le certificat est jugé avant le premier octet envoyé. |
| `src/page/proxmox` | Lire les réponses de Proxmox. Tout y est vérifié : au-delà, les types sont sûrs. |
| `src/page/servers` | La page de connexion, et `Session`, qui tient un serveur à jour. |
| `src/page/overview`, `history` | La vue d’ensemble et ses courbes. |
| `src/page/shell` | La barre latérale et la place de chaque page (`Subject`). |
| `src/page/design` | Blocs, boutons, jauges, nombres en français. |
| `tests/replay.ts` | Le Proxmox rejoué, avec de vraies réponses relevées le 1er janvier 2027. Ses courbes sont inventées. |

Faites : connexion, barre latérale, vue d’ensemble. Une page qui manque le dit (`Later`, dans `App.tsx`).
