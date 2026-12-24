# ATMOS

*Weather, made atmospheric.* Application météo iPhone (iOS 17 et plus) et ses widgets, en Swift et SwiftUI, sans dépendance externe.

Direction artistique : un observatoire atmosphérique. Les lignes tracées sur le ciel sont de vraies isobares, calculées à partir de 63 points de pression Open-Meteo autour du lieu. Le cuivre ne marque que « ici » et « maintenant ».

## Installer sans Mac

1. Récupérez `ATMOS.ipa` dans la version « derniere-version » de ce dépôt.
2. Sur un ordinateur Windows ou Mac, installez [AltStore Classic](https://altstore.io) et suivez son guide pour l'ajouter à l'iPhone.
3. Dans AltStore, onglet My Apps, touchez + et choisissez `ATMOS.ipa`.
4. **Si AltStore propose de retirer les extensions, gardez-les : ce sont les widgets.**
5. Ouvrez ATMOS, choisissez un lieu, puis ajoutez les widgets depuis l'écran d'accueil.
6. Vérifiez Réglages > Widgets > Liaison avec l'app : elle doit être « Active ».

Avec un compte Apple gratuit, la signature expire au bout de 7 jours : il faut la renouveler dans AltStore.

## Installer avec un Mac

Ouvrez `ATMOS.xcodeproj` (Xcode 16 ou plus), choisissez votre équipe pour les cibles ATMOS et ATMOSWidgets, puis lancez sur l'iPhone. Si l'identifiant est déjà pris, changez-le dans les deux cibles, et l'App Group dans `Config/ATMOS.entitlements` et `Core/SharedContainer.swift`.

## Organisation

| Dossier | Rôle |
|---|---|
| `App` | Démarrage, état global, arrière-plan |
| `Core` | Réseau, mise en forme, alertes, App Group |
| `Models` | Modèles typés |
| `Services` | Météo, radar, position, notifications, cache |
| `Features` | Accueil, Prévisions, Radar, Réglages |
| `Widgets` | Vues des widgets et extension WidgetKit |
| `Shared` | Design system et images communes |

`swift test` vérifie la logique sans Xcode. `Tools` régénère le projet et les ciels.

## Limites connues

- iOS décide du moment où les widgets et les tâches de fond s'actualisent. Une alerte peut arriver tard ou ne pas partir.
- L'alerte de pluie imminente n'existe que là où Open-Meteo a un modèle natif au quart d'heure (Europe de l'Ouest et centrale, États-Unis).
- Les widgets suivent la position de l'iPhone si on les y autorise, au rythme de leurs actualisations : le changement de ville n'est pas immédiat.
- Le radar montre les 2 dernières heures, sans prévision, avec un détail limité au zoom 7 de RainViewer.

## Sources

Prévisions [Open-Meteo](https://open-meteo.com/) (CC BY 4.0, usage non commercial). Radar [RainViewer](https://www.rainviewer.com/) (usage personnel et éducatif).
