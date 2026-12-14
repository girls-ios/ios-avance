# Kit d'audit · ios-avance

Bienvenue. Vous auditez notre projet en **boîte blanche** : vous avez le code, le dossier sécurité et la liste des limites que nous connaissons déjà. Ce que nous attendons de vous : des failles précises et reproductibles, notées avec la grille OWASP MASVS v2.

## 1. Le projet en une minute

Une app iOS (`Avance`) et un agent macOS de barre de menus (`AvanceAgent`). L'iPhone appairé prouve sa présence au Mac par Bluetooth Low Energy (défi chiffré toutes les 2 s). Quand l'iPhone s'éloigne ou ne répond plus, le Mac se verrouille.

**Notre argument central** : le pire cas acceptable est un verrouillage manqué ou en retard, **jamais un déverrouillage**. Aucun chemin de code ne doit ouvrir la session macOS. Toute faille qui contredit cela est Critique.

Lire d'abord : [`README.md`](../../README.md) (structure, protocole en bref), le **dossier sécurité** remis en zip avec ce kit (STRIDE, matrice menaces → tests, architecture et crypto J2, red team J3, tests matériel J3), puis [`docs/ecarts-architecture.md`](../ecarts-architecture.md) (écarts entre le dossier et le code).

## 2. Périmètre

| Dans le périmètre | Hors périmètre |
|---|---|
| Le dépôt à l'étiquette `audit-j4` (voir §3) | Les commits postérieurs à l'étiquette |
| `AvanceCore/` : trames, appairage QR, handshake ECDH + ECDSA, canal AES-GCM, présence, garde de verrouillage, stockage des clés | macOS et iOS eux-mêmes (failles du système) |
| `Apps/iOS/` et `Apps/macOS/`, LaunchAgent et scripts | Attaques sur un appareil qui n'est pas à nous ou à vous |
| Le protocole BLE entre les deux appareils, à la séance encadrée | Ingénierie sociale contre les membres du groupe |
| Le dossier sécurité : vous pouvez contester nos sévérités et nos limites | Déni de service par brouillage radio |

Version auditée : étiquette **`audit-j4`** = commit `d79a4397` de `main` (13 décembre 2026).

**Échéance : rapport d'audit rendu le 15 décembre 2026**, jour de la soutenance.

## 3. Obtenir et compiler le code

Il vous faut un Mac avec **Xcode 16 ou plus récent**, un iPhone avec Face ID (iOS 17+) et un compte Apple gratuit.

```sh
git clone https://github.com/girls-ios/ios-avance.git
cd ios-avance
git checkout audit-j4    # ou : git checkout d79a4397
swift test --package-path AvanceCore   # 133 tests attendus, tous verts
```

1. Ouvrir `Avance.xcodeproj`. Si Xcode refuse le projet : `brew install xcodegen && xcodegen` (fichier `project.yml`).
2. Pour **chaque cible** (`Avance` et `AvanceAgent`), onglet *Signing & Capabilities* : choisir votre équipe (compte gratuit) et **changer le Bundle Identifier** (`fr.m2.avance.ios` → `fr.m2.avance.ios.<votre-groupe>`, idem pour `fr.m2.avance.mac`). Un identifiant ne peut appartenir qu'à un seul compte.
3. iPhone : schéma `Avance`, votre iPhone en destination, ⌘R. Puis Réglages > Général > VPN et gestion de l'appareil > faire confiance au développeur.
4. Mac : schéma `AvanceAgent`, destination *My Mac*, ⌘R. L'icône apparaît dans la barre de menus.
5. Réglage du Mac : Réglages Système > Écran verrouillé > « Exiger le mot de passe après la mise en veille » = **Immédiatement** (sinon l'agent affiche une alerte, c'est voulu).
6. Appairage : menu de l'agent > « Appairer un iPhone… », puis dans l'app « Scanner le QR du Mac ».

Avec un compte gratuit, **l'app iOS expire après 7 jours** : réinstallez-la (⌘R) si elle refuse de s'ouvrir.

Outils utiles, tous gratuits : Console.app (filtre `AvanceAgent`), LightBlue ou nRF Connect sur un second téléphone pour observer le BLE, `log stream --predicate 'process == "AvanceAgent"'`.

## 4. Séance encadrée sur nos appareils

Une séance d'environ 2 h, avant le 15 décembre, sur notre iPhone et notre Mac, avec un membre de notre groupe présent, pour les attaques qui demandent un vrai couple appairé (éloignement, relais, rejeu radio, app tuée). Date à convenir : `<à compléter>`.

Vous pouvez aussi monter votre propre couple iPhone + Mac avec le §3, c'est même conseillé pour la lecture du code.

## 5. Règles d'engagement

- Attaques **uniquement** sur nos appareils pendant la séance, ou sur les vôtres.
- **Aucune donnée réelle** : sessions macOS de test, pas de comptes personnels.
- Pas d'attaque radio hors de la salle, pas de brouillage.
- Ne modifiez pas notre dépôt : remontez les failles en issues (§7). Pas de PR de correctif de votre part, la correction est notre travail noté.
- Une faille Critique (déverrouillage, présence simulée sans l'iPhone) se signale **le jour même** à la cheffe de projet, en plus de l'issue.

## 6. Ce que nous savons déjà (limites déclarées)

Ces points sont connus et assumés, avec leur justification dans le dossier sécurité. Vous pouvez les **contester** (sévérité sous-estimée, parade possible que nous n'avons pas vue), mais les retrouver tels quels ne compte pas comme une nouvelle faille.

| ID | Limite | Ce qui reste derrière |
|---|---|---|
| S3 | **Relais BLE** : un attaquant qui relaie le signal entre l'iPhone éloigné et le Mac maintient la présence. La puissance du signal (RSSI) ne mesure pas la distance de façon fiable et le Mac n'a pas d'UWB. | Délai de réponse aux défis (< 1 s), seuil RSSI −80 dBm, verrouillage par inactivité de macOS |
| S5 | **Téléphone oublié près du Mac** : le Mac reste ouvert. La détection d'immobilité a été retirée de la v1 (trop de faux positifs). | Verrouillage par inactivité de macOS |
| E3 | **Clé de présence sans biométrie** : la réponse aux défis n'exige pas Face ID, sinon l'app ne marche pas téléphone en poche. Un iPhone volé et gardé près du Mac maintient la présence. | Face ID exigé pour l'appairage et le désappairage ; verrouillage par inactivité |
| D3 | **`kill -9` de l'agent** par un attaquant déjà dans la session : plus de verrouillage. « Quitter » exige l'authentification, le LaunchAgent relance l'agent, l'iPhone affiche « Mac injoignable ». | Alerte sur l'iPhone, relance automatique |
| D6 | **API privée** `SACLockScreenImmediate` (chargée par `dlopen`) pour verrouiller : non documentée, peut changer avec macOS. Repli sur `pmset displaysleepnow`. | Vérification après coup et relance toutes les 3 s |

Constats récents de notre red team (inutile de les redécouvrir, mais vous pouvez vérifier le correctif) :

| Issue | ID | Constat | Statut |
|---|---|---|---|
| [#8](https://github.com/girls-ios/ios-avance/issues/8) | E7 | Grâce de 30 s au démarrage et après déverrouillage, au lieu de 15 s | Corrigée (PR 16) : 15 s après déverrouillage, 30 s seulement au lancement de l'agent |
| [#9](https://github.com/girls-ios/ios-avance/issues/9) | E7 | App Nap ou veille pourraient retarder le verrouillage | App Nap désactivé (PR 16) ; test matériel encore ouvert |

Notre propre red team J3 a aussi trouvé et corrigé #6, #7, #12, #13 (PR 15). Les écarts entre dossier et code sont listés dans [`docs/ecarts-architecture.md`](../ecarts-architecture.md).

## 7. Remonter une faille

Une **issue GitHub par faille** sur `girls-ios/ios-avance`, avec le modèle « Faille d'audit J4 » (bouton *New issue*). Si vous n'avez pas les droits, envoyez-nous le tableau des failles du rapport et nous ouvrons les issues en vous citant.

Sévérités (les mêmes pour les deux groupes) :

| Sévérité | Définition | Notre engagement |
|---|---|---|
| Critique | Déverrouille le Mac, ou simule la présence sans l'iPhone | Corrigée avant J5 |
| Haute | Verrouillage manqué ou en plus de 15 s, fuite d'une clé ou d'un secret | Corrigée avant J5 |
| Moyenne | Fuite d'information, déni de service réversible | Corrigée si possible, sinon limite documentée |
| Basse | Durcissement | Backlog |

Chaque faille reçoit une réponse écrite dans l'issue : **corrigée** (lien PR + test), **acceptée** comme limite, ou **contestée** avec justification. Nous vous demanderons de revérifier les correctifs.

Le rapport final suit [`modele-rapport.md`](modele-rapport.md).

## 8. Contacts

- Cheffe de projet : Lyna MEDJEDOUB (`@lynouchka`)
- Architecte sécurité : Hajar KHETTOU (`@hajar-khettou`)
- Red team J4 : Christina LOPES (`@atina92`)
