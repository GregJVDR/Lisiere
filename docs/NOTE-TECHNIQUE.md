# Note technique : ce que macOS permet, et ce qu'il ne permet pas

## En bref

- Aucune API publique ne donne la position des doigts à une app en arrière-plan. Lisière dépend donc d'un framework privé, `MultitouchSupport`.
- L'app ne peut pas être publiée sur le Mac App Store. Elle peut être signée et notariée pour une distribution directe.
- Une mise à jour de macOS peut casser la lecture du trackpad, la luminosité ou Mission Control sans préavis.

## Lecture du trackpad

| Voie | Position exacte des doigts | En arrière-plan | Statut |
|---|---|---|---|
| `NSTouch` / `NSEvent` | oui | non, seulement au-dessus de ses propres vues | public |
| `CGEventTap` | non : pointeur, clics, défilement | oui | public |
| IOKit HID | non exploitable simplement : rapports propriétaires, périphérique tenu par le pilote | oui | public, format non documenté |
| **`MultitouchSupport`** | **oui, 0 à 1 sur chaque axe** | **oui** | **privé** |

Lisière combine deux mécanismes. `MultitouchSupport` lit les doigts, sans rien bloquer. Un `CGEventTap` actif avale pendant la session les mouvements, clics, défilements et gestes système.

Les fonctions privées sont chargées avec `dlsym`. Si Apple en retire une, l'app démarre quand même et la lecture est indiquée comme indisponible. En revanche, un changement de la structure `MTTouch` donnerait des positions fausses, sans erreur : c'est le principal risque à chaque version majeure.

### Trackpad intégré et Magic Trackpad

- Les coordonnées sont normalisées, donc le même code sert aux deux. Le rapport largeur/hauteur est lu sur chaque appareil pour qu'un cercle reste un cercle.
- Le Magic Trackpad peut se brancher à chaud. Il est détecté par IOKit et la liste est reconstruite. Sa latence dépend du Bluetooth. Ce cas n'a pas encore été testé.
- **Capot fermé, le trackpad intégré est inaccessible.** Sans Magic Trackpad, Lisière se met en pause, pour ne pas figer une souris pour rien.
- La Magic Mouse est ignorée.

### Limites du blocage

- Le blocage s'applique à tous les pointeurs. Une souris branchée est aussi figée pendant la session.
- Les gestes système passent par des types d'événements non documentés (29 à 32). Certains pourraient encore atteindre le Dock selon la version de macOS.

## Détection d'Option droite

Le cahier des charges cite `NX_DEVICERCMDKEYMASK`. Dans `IOLLEvent.h`, cette constante (`0x10`) désigne **Commande droite**. Option droite est `NX_DEVICERALTKEYMASK` (`0x40`), associée au code `kVK_RightOption` (`0x3D`). Lisière vérifie les deux. `deviceIndependentFlags` ne convient pas, car il efface justement la distinction gauche/droite.

Un champ de mot de passe active la saisie sécurisée, qui peut masquer des événements clavier. Une vérification de l'état matériel, quatre fois par seconde pendant la session, sert à libérer le pointeur si le relâchement a été manqué.

## Permissions

| Permission | Usage | Nécessaire |
|---|---|---|
| Accessibilité | bloquer le pointeur, envoyer les touches média et les raccourcis | oui |
| Surveillance de l'entrée | écouter le clavier | selon le système ; l'assistant le signale |

Seul l'utilisateur peut les accorder. Une permission est attachée à la signature de l'app : avec une signature ad hoc, chaque compilation compte comme une nouvelle app. L'app voit seulement qu'une touche a été pressée ; elle ne lit ni n'enregistre laquelle, hors modificateurs.

## Actions

| Action | Moyen | Statut | Limite |
|---|---|---|---|
| Volume | CoreAudio | public | certaines sorties HDMI ou DisplayPort n'ont pas de volume réglable |
| Luminosité, écrans gérés par macOS | `DisplayServices` | privé | |
| Luminosité, autres écrans | DDC/CI par `IOAVService` | privé | Apple Silicon seulement ; dépend de l'écran, du câble et de l'adaptateur |
| Média | touches média simulées | événement public, codage non documenté | macOS choisit l'app qui les reçoit |
| Mission Control | `CoreDockSendNotification` | privé | repli sur `Mission Control.app` si la fonction disparaît |

`MediaRemote`, cité dans le cahier des charges, n'est pas utilisé. Depuis macOS 15.4, lire le titre en cours exige un droit qu'Apple n'accorde pas aux apps tierces. Lisière affiche le titre seulement quand Musique ou Spotify le diffuse.

## Distribution

- **Mac App Store : non.** La règle 2.5.1 n'autorise que les API publiques, et le bac à sable y est obligatoire. Une version compatible devrait abandonner les zones du trackpad.
- **Notarisation : oui en principe.** C'est une analyse automatique de sécurité, pas une revue des API utilisées. Il faut un certificat Developer ID (compte développeur payant) et le Hardened Runtime, déjà activé. Elle n'a pas été essayée.
- **Intel.** Le binaire contient x86_64, mais il n'a tourné que sur Apple Silicon. DDC n'y fonctionne pas.

## Performances

| Mesure | Résultat |
|---|---|
| Reconnaissance, par trame (Debug, données simulées) | environ 0,002 ms |
| CPU au repos | 0,0 % |
| Empreinte mémoire | environ 14 Mo |
| Fuites (`leaks`, app au repos sans permission) | 0 |

La latence complète, du doigt à l'écran, n'est pas mesurée : il faut un doigt réel sur le trackpad. Chaque session écrit dans le journal le temps entre la réception d'une trame et la fin de son traitement. Le délai d'activation de 120 ms s'ajoute une seule fois, à l'appui sur la touche ; il est réglable jusqu'à 0.

## Ce qui a été vérifié

Sur un MacBook Pro Apple Silicon, macOS 27.2 :

- à la main, sur le trackpad intégré : volume, luminosité, boutons média, cercle vers Mission Control et retour immédiat du pointeur au relâchement ;
- compilation universelle, signature et 24 tests unitaires ;
- lecture et réécriture de la luminosité par DDC sur un écran externe. Un second écran ne répond pas au DDC : le HUD affiche alors « Luminosité non réglable sur cet écran ».

Pas encore vérifié : Magic Trackpad, Mac Intel, versions de macOS antérieures à 27.2, latence complète du doigt à l'écran.
