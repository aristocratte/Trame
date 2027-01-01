# Trame : direction d’interface

À lire avant de créer ou de modifier un écran. Les valeurs vivent dans `App/DesignSystem/Theme.swift`, ce document dit comment s’en servir.

## D’où ça vient
Le style reprend ce qu’Aris a validé sur un intranet (décembre 2026) et les galeries qu’il a choisies : PanelOUI, Loopo, Linear. On part de composants éprouvés, on n’invente pas de métaphore graphique : la carte de points de la première version et les graphiques en points de la deuxième ont été rejetés.

## Règles
- Surfaces pleines : fenêtre, page, bloc, contrôle, chacune un ton au-dessus de la précédente. Ni dégradé, ni verre, ni lueur, ni ombre au repos.
- Ni cadre autour d’un bloc, ni trait de séparation, ni pastille, ni étiquette, ni majuscules, ni numérotation.
- L’accent est l’orange de Proxmox : ce qui est choisi, allumé, ou la seule chose à presser. Pas de violet.
- Une mesure garde sa couleur partout : processeur orange, mémoire bleue, réseau vert d’eau, disque rose. Vert, ambre et rouge ne servent qu’à un état.
- La police à chasse fixe est réservée à la console, aux journaux et aux fichiers de configuration.
- Aucune phrase d’explication à l’écran. Une précision technique va dans une infobulle.
- Rien d’affiché qui ne réponde pas. Ce qui sert rarement se déplie sous « Avancé », rien n’est caché pour de bon.

## Se déplacer
Tout est à gauche, comme sur cet intranet : pas d’onglets en haut de page. La machine choisie s’ouvre dans la barre latérale avec ses sections, sur un fond à elle, et les autres restent à un clic. Passer d’une machine à l’autre garde la section, pour comparer. ⌘K trouve tout le reste.

Quatre groupes : les machines, les stockages, le serveur lui-même (une page par sujet, `HostSection`), les tâches. Une machine en préparation y a sa place comme les autres, avec les mêmes sections : on règle tout avant de la créer.

## Composants
- `KeyFigure` : un chiffre clé dans un cadre, avec sa jauge en traits. Le presser change ce qui est montré dessous.
- `Block` : une partie de page. `ListRow` : un objet et ses commandes. `FactRow` : un nom et sa valeur.
- `ChoiceCard` : un choix qui mérite un dessin. `Segments` : un choix court. `PickerField` : une longue liste. `ToggleSet` : plusieurs valeurs à la fois.
- `SwitchRow`, `PickerRow`, `TextRow`, `NumberRow` : un réglage par ligne, décrit une seule fois par un `OptionEntry`, que la recherche ⌘K retrouve.
- `NumberEntry` : un nombre compte dès qu’il est tapé ; impossible, il rougit et ne change rien. `ParagraphEntry` : plusieurs lignes.
- `SheetFrame` : une fenêtre pour ce qui demande plusieurs réponses. Son bouton reste éteint tant qu’un champ est rouge. Sans `confirmation`, elle ne fait que montrer, et se ferme.
- `Confirmation` : une question avant ce qui coupe un service. `TypedNameSheet` : un nom à taper avant ce qui efface pour de bon.
- `FloatingBar` : ce qui attend une décision (réglages modifiés, machine à créer, machines choisies). C’est la seule chose qui porte une ombre.
- `RefusalNotice` : ce que Proxmox a refusé, dans ses mots. Ce qui a été tapé n’est jamais perdu.

## Modifier une machine
Les réglages changés s’accumulent et partent ensemble avec « Appliquer », dans la barre qui flotte en bas de la page. Un point orange marque ce qui est changé, une horloge ce qui attend un redémarrage. Ce que Proxmox fait comme une tâche (démarrer, sauvegarder, agrandir un disque) part tout de suite et se suit dans l’en-tête.

## Régler le serveur
Ce qui tient en une réponse se règle sur place, le reste dans une `SheetFrame` déjà remplie, envoyée dès qu’on la confirme. Ce qui peut couper l’accès au serveur (réseau, pare-feu, services, comptes) le dit avant, en nommant ce qui sera coupé.

Proxmox réserve quelques réglages à root avec son mot de passe : l’app le demande au moment où il le faut, le garde en mémoire un quart d’heure, et un cadenas le montre dans la barre latérale.

## L’app
Clair, sombre ou comme le Mac, dans les réglages (⌘,). La couleur d’accent du système (`AccentColor`) suit celle du thème.

Le logo est un T fait de fils qui se croisent, comme la trame d’un tissu, avec l’épaisseur des traits d’une jauge. `Tools/Icon/icon.swift` le dessine une seule fois et en tire l’icône du Mac (`Resources/AppIcon.icon`), la marque dans l’app (`AppTile`) et les fichiers de `design/logo`. Toujours à plat : orange sur sombre, sombre sur orange, jamais deux couleurs dans les fils.
