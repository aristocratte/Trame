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
| `src/main` | La fenêtre, la connexion, les serveurs gardés, les notifications. Le certificat est jugé avant le premier octet envoyé. |
| `src/page/proxmox` | Ce qu’on lit de Proxmox et ce qu’on lui demande. Tout y est vérifié : au-delà, les types sont sûrs. |
| `src/page/servers` | La page de connexion, la liste des serveurs, et `Session`, qui tient un serveur à jour. |
| `src/page/overview`, `history` | La vue d’ensemble, ses courbes, et ce qu’on fait à plusieurs machines à la fois. |
| `src/page/machines`, `newMachine` | Une machine : matériel, options, instantanés, sauvegardes, pare-feu, accès. Et celles qu’on crée. |
| `src/page/host` | Le serveur lui-même : console, réseau, disques, sauvegardes planifiées, pare-feu, comptes, notifications, mises à jour, système. |
| `src/page/consoles` | Le terminal (xterm.js) et l’écran des VM (noVNC). |
| `src/page/storages`, `tasks`, `palette`, `news`, `settings` | Les stockages, les tâches, la recherche (Ctrl K), ce qui est annoncé, les réglages (Ctrl ,). |
| `src/page/shell` | La barre latérale et la place de chaque page (`Subject`). |
| `src/page/design` | Blocs, boutons, champs, fenêtres, jauges, nombres en français. |
| `tests/replay.ts` | Un Proxmox joué sur cet ordinateur, derrière son propre certificat. Ses machines, ses adresses et ses mesures sont inventées. |

`node --run pack` fabrique l’installeur dans `release/`. Il n’est pas signé : Windows prévient avant de l’ouvrir.

Pas encore là : les réseaux virtuels (SDN), la haute disponibilité, la réplication, Ceph, et l’import depuis ESXi.
