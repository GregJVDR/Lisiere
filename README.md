<p align="center"><img src="docs/banner.svg" alt="Lisière" width="100%"></p>

<p align="center"><b>Français</b> · <a href="README.en.md">English</a></p>

<h3 align="center">Maintenez Option droite : votre trackpad devient une surface de contrôle.</h3>

<p align="center">
  <a href="https://github.com/GregJVDR/Lisiere/releases/latest"><img src="https://img.shields.io/github/v/release/GregJVDR/Lisiere?label=t%C3%A9l%C3%A9charger&color=6b85ff" alt="Télécharger la dernière version"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-24242c" alt="macOS 14 ou plus récent">
  <img src="https://img.shields.io/badge/Swift-AppKit%20%2B%20SwiftUI-24242c" alt="Swift, AppKit et SwiftUI">
</p>

<p align="center"><img src="docs/demo.webp" width="600" alt="Démonstration : volume sur le bord droit, luminosité sur le bord gauche, lecture/pause en haut, puis un cercle qui ouvre Mission Control"></p>
<p align="center"><sub>Le vrai affichage de l'app, avec un doigt simulé.</sub></p>

## Les gestes

| Où | Geste | Action |
|---|---|---|
| **Bord droit** | glisser vers le haut ou le bas | Volume |
| **Bord gauche** | glisser vers le haut ou le bas | Luminosité de l'écran sous le pointeur |
| **Barre du haut** | toucher | Précédent, Lecture/Pause, Suivant |
| **Centre** | tracer un cercle | Mission Control |

Relâchez la touche et le trackpad redevient normal aussitôt.

Six autres tracés sont reconnus : quatre traits (gauche, droite, haut, bas) et deux chevrons (Λ et V). Associez-les dans les réglages à une app, un raccourci clavier ou un raccourci de l'app Raccourcis.

**Vous écrivez avec Option droite ?** Aucun souci : taper une touche annule la surface, donc `{`, `[` et `|` s'écrivent comme d'habitude.

## Installer

1. Téléchargez le fichier `.zip` de la [dernière version](https://github.com/GregJVDR/Lisiere/releases/latest) et ouvrez-le.
2. Glissez **Lisière** dans le dossier **Applications**, puis ouvrez-la.
3. macOS bloque la première ouverture. Allez dans **Réglages Système > Confidentialité et sécurité**, descendez jusqu'au message sur Lisière et cliquez sur **Ouvrir quand même**.
4. L'assistant s'ouvre : accordez l'**Accessibilité** et, s'il le demande, la **Surveillance de l'entrée**.

> [!IMPORTANT]
> L'app n'est pas notarisée : Apple ne l'a pas analysée, d'où le blocage à l'étape 3. Si vous préférez, lisez le code et [compilez-la vous-même](#compiler). Après une mise à jour, macOS peut redemander les permissions.

## Vie privée

- Lisière ne se connecte pas à Internet.
- Elle sait qu'une touche a été pressée, pour s'effacer pendant la frappe, mais ne lit pas laquelle, hors touches modificatrices.
- Les positions des doigts ne sont utilisées que pendant le maintien de la touche, et ne sont jamais enregistrées.

## Réglages

Touche d'activation, maintien ou bascule, délais, taille des zones, sensibilité, actions, position de l'affichage : tout se règle depuis l'icône de la barre de menu. Les réglages s'exportent et s'importent en JSON, même partiel :

```json
{
  "trigger": { "key": "rightOption", "mode": "hold", "delay": 0.12 },
  "gestures": {
    "circle": { "kind": "missionControl" },
    "chevronDown": { "kind": "openApp", "argument": "/System/Applications/Notes.app" }
  }
}
```

## Limites

- **API privées.** macOS n'offre aucune API publique pour lire les doigts en arrière-plan. Une mise à jour du système peut donc casser l'app, et le Mac App Store est exclu.
- **Testée** sur le trackpad intégré d'un MacBook Pro Apple Silicon, sous macOS 27.2. Le Magic Trackpad et les Mac Intel sont prévus dans le code, mais pas encore testés.
- **Écrans externes.** La luminosité dépend de l'écran, du câble et de l'adaptateur. Si un écran ne répond pas, l'app le dit.
- **Souris.** Elle est figée elle aussi pendant que la surface est active.

Le détail est dans la [note technique](docs/NOTE-TECHNIQUE.md).

## Compiler

Il faut Xcode 16 ou plus récent. Il n'y a aucune dépendance.

```bash
git clone https://github.com/GregJVDR/Lisiere.git && cd Lisiere
```

```bash
scripts/install.sh   # compile, signe et installe dans /Applications
```

```bash
scripts/test.sh      # lance les tests unitaires
```

Avec `xcodebuild` directement :

```bash
xcodebuild -project Lisiere.xcodeproj -scheme Lisiere -configuration Release -derivedDataPath build.noindex/DerivedData build
```

<details>
<summary><b>Architecture</b></summary>

```
Lisiere/
  App/         démarrage, barre de menu, ControlSession (relie toutes les couches)
  Input/       touche (CGEventTap), lecture du trackpad, blocage du pointeur
  Gestures/    zones, suivi des doigts, reconnaissance des tracés (code pur)
  Actions/     volume, luminosité, DDC, média, Mission Control
  HUD/         panneau transparent et vues
  Settings/    modèle JSON, enregistrement, fenêtre de réglages
  Onboarding/  permissions et assistant
LisiereTests/  tests unitaires
scripts/       installation, tests, icône, animation, archive publique
```

Une trame tactile passe par `TrackpadReader`, `GestureEngine` et `ControlSession`, puis déclenche l'action et met à jour l'affichage. Les écritures lentes (Bluetooth, DDC) ont leur propre file et ne gardent que la dernière valeur.

</details>
