# Microsoft Store listing in French

The French text of the [Store page](https://apps.microsoft.com/detail/9PNDTLNTJ82T), to paste into Partner Center (*Store listings > Manage languages > French (France)*). It says the same as the English one in [listing.md](listing.md), which is written first.

**Applies from:** 1.8.0, the first release in French ([ADR-017](../architecture/decisions/ADR-017-language-support.md)). Until the Store offers it, the page must not promise a French app.

**Before the submission**

1. Partner Center wants the pictures for each language separately. [listing.md](listing.md) says how to render them; the French ones are in the folder `fr`.
2. *What's new in this version* is translated from `docs/releases/v<version>.md` in plain words. It has room for 1500 characters.

## Short description

> Voyez ce que Windows fait vraiment, et ce qui se passait quand un problème est survenu. Pulse ne fait qu'observer, et tout reste sur votre PC.

## Description

```text
Pulse Diagnostics montre ce que fait Windows, avec des mots que l'on comprend. Quand une application plante ou que le PC ralentit, vous voyez ce que Windows a signalé et quelles applications utilisaient le PC à ce moment-là.

• Chronologie : les événements de Windows en langage clair, à côté d'un graphique de l'activité du PC
• État du système : processeur, mémoire, disque, réseau et carte graphique, avec les applications qui les utilisent le plus
• Historique : les sept derniers jours, une ligne par jour
• Plantages : quelle application a planté, pourquoi, combien de fois, et ce que vous pouvez faire
• Inventaire : le matériel, les pilotes, les services et les applications de ce PC
• Rapports : PDF, page web, CSV ou JSON, avec les données personnelles masquées
• Assistant (facultatif) : posez vos questions sur ce PC à une IA qui fonctionne sur celui-ci, avec Ollama ou LM Studio

PULSE NE FAIT QU'OBSERVER
Pulse ne modifie rien dans Windows, ne ferme aucun programme et ne nettoie rien.

CE QUE PULSE CONSERVE SUR VOTRE PC
Pour pouvoir montrer ce qui se passait quand un problème est survenu, Pulse enregistre une fois par minute à quel point le PC est occupé et quelles applications l'utilisent le plus, même quand sa fenêtre est fermée. Il conserve les 7 derniers jours sur ce PC et ne les envoie nulle part. Les titres des fenêtres, les fichiers, les sites web et ce que vous tapez ne sont jamais enregistrés. Les autres utilisateurs du PC ne voient pas le nom de vos applications. Vous pouvez désactiver l'historique et le supprimer dans Paramètres, sous Confidentialité et historique. Supprimez-le à cet endroit avant de désinstaller Pulse : le Store ne le fait pas.

SANS COMPTE, SANS CLOUD, SANS TÉLÉMÉTRIE
Pulse est gratuit et open source.
```

## Product features

One line each in Partner Center:

- Les événements de Windows en langage clair
- Ce que faisait le PC quand un problème est survenu
- Sept jours d'historique, conservés uniquement sur votre PC
- Processeur, mémoire, disque, réseau et carte graphique en un coup d'œil
- Les plantages, leur cause et ce que vous pouvez faire
- Matériel, pilotes, services et applications au même endroit
- Des rapports en PDF, page web, CSV ou JSON
- Fonctionne avec une IA sur votre propre PC, si vous le souhaitez
