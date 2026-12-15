# Grille MASVS v2 appliquée à ios-avance

Auditrice : Christina LOPES · version `d79a4397` · grille préparée avec l'aide de Claude, **constats et sévérités validés par l'auditrice le 14 décembre 2026**.

Légende : **OK** = vérifié conforme · **C-xx** = constat · **Limite** = limite déjà déclarée dans le dossier · **N/A** = sans objet, avec la raison.

## Constats proposés

| ID | Constat | MASVS | Menace | Sévérité proposée | Preuve | Recommandation | Statut |
|---|---|---|---|---|---|---|---|
| C-01 | Un tiers qui voit le QR (photo, écran partagé) dans les 60 s et répond avant l'iPhone légitime est appairé à sa place. Le Mac affiche « iPhone appairé » sans dire lequel ; l'iPhone légitime reste « En attente du Mac ». L'iPhone du tiers devient alors la clé de présence. | AUTH-1, PLATFORM-3 | S4 | **Haute** (validée) | `AgentModel.swift:97` enregistre le premier iPhone qui répond ; aucun code de vérification affiché. Test : scanner le QR avec un 2e iPhone avant le sien. | Code de 6 chiffres dérivé du transcript, affiché sur l'iPhone seul et tapé sur le Mac (3 essais, 60 s) ; le Mac n'enregistre l'iPhone que si le code tapé est le bon. | [#25](https://github.com/girls-ios/ios-avance/issues/25), correctif dans cette PR |
| C-02 | N'importe quel appareil BLE à portée qui s'abonne au service de l'iPhone prend la place du Mac : l'iPhone ferme le canal en cours et refuse les écritures du vrai Mac, qui passe en Doute puis verrouille. | NETWORK-1, RESILIENCE | D4 | **Moyenne** (validée) | `PeripheralService.swift:137` remplace le central abonné ; `PhoneModel.swift:160` ferme le canal à chaque `handshakeInit`. Test : LightBlue s'abonne à la caractéristique 5E03. | Garder le central courant tant que la session chiffrée répond ; ne basculer qu'après un handshake réussi du nouveau. | [#26](https://github.com/girls-ios/ios-avance/issues/26), acceptée comme limite (échec du côté sûr), reportée après J5 |
| C-03 | Le Face ID de l'appairage est un simple booléen (`evaluatePolicy`), pas lié à une opération de clé ; la clé Face ID publique est acceptée par le Mac sans preuve de possession. | AUTH-2, CRYPTO-2 | E1 | Basse | `PhoneModel.swift:71` ; `Handshake.swift:226`. | Signer la réponse d'appairage avec la clé Face ID (déclenche Face ID et prouve la possession). | [#27](https://github.com/girls-ios/ios-avance/issues/27), corrigée (PR 23) |
| C-04 | Sur macOS, le Keychain utilisé est le trousseau « fichier » historique : `kSecAttrAccessible` y est ignoré, et un autre programme de la session peut demander à lire ou remplacer les clés publiques de l'iPhone (avec une invite). | STORAGE-1 | E4 | Basse | `KeyStorage.swift:31`, pas de `kSecUseDataProtectionKeychain`. | Ajouter `kSecUseDataProtectionKeychain: true` côté Mac (vérifier que la signature gratuite l'accepte). | [#28](https://github.com/girls-ios/ios-avance/issues/28), corrigée dans le code (PR 23) ; inactive avec la signature gratuite (repli observé au test du 14/12), limite acceptée |
| C-05 | Sans Secure Enclave (Mac Intel sans puce T2), la clé d'identité du Mac est logicielle, et seul le journal le signale. | CRYPTO-2 | I5 | Basse | `KeyStorage.swift:109`, `AgentModel.swift:64`. | Afficher un avertissement dans la fenêtre de l'agent. | [#29](https://github.com/girls-ios/ios-avance/issues/29), avertissement ajouté (PR 23) puis retiré de la fenêtre (PR 40), signalé dans le journal seulement : limite acceptée |
| C-06 | Le journal unifié reçoit les événements en clair (`privacy: .public`) : un administrateur peut reconstituer les heures de présence et le RSSI avec `log show`. Aucune clé ni défi n'y figure. | PRIVACY-1, STORAGE-2 | I3 | Basse | `EventLog.swift:18` (iOS et macOS). | Marquer RSSI et horaires en `.private`, ou accepter et documenter. | [#30](https://github.com/girls-ios/ios-avance/issues/30), corrigée (PR 23) |

## Contrôles

| Contrôle | Résultat | Preuve |
|---|---|---|
| **STORAGE-1** Données sensibles stockées sûrement | OK iOS · C-04 macOS | Clés privées en Secure Enclave, blob et clés du pair au Keychain `AfterFirstUnlockThisDeviceOnly` (`KeyStorage.swift:31-35`) |
| **STORAGE-2** Pas de fuite | OK · C-06 | Aucun secret journalisé (relecture des appels `journal`), pas de presse-papier, QR jamais écrit sur disque |
| **CRYPTO-1** Crypto forte et bien utilisée | OK | CryptoKit seul : ECDH P-256 éphémère, ECDSA P-256, HKDF-SHA256 (sel = nonces, info = transcript), AES-256-GCM, nonce = préfixe de sens + compteur, en-tête en AAD (`SecureChannel.swift`, `Handshake.swift`) ; 133 tests |
| **CRYPTO-2** Gestion des clés | OK · C-03, C-05 · Limite | Secret de QR 256 bits, 60 s, usage unique (`Pairing.swift`) ; clés de session par connexion ; renouvellement toutes les 15 min reporté (`docs/ecarts-architecture.md`) |
| **AUTH-1** Protocole d'authentification | OK · C-01 | Signatures des deux côtés sur le transcript ; clé du Mac épinglée depuis le QR [S4] ; défi aléatoire, réponse < 1 s |
| **AUTH-2** Authentification locale | OK · C-03 | Clé Face ID `biometryCurrentSet` pour le désappairage (`KeyStorage.swift:126`) |
| **AUTH-3** Opérations sensibles | OK | Pause, désappairage local et Quitter exigent l'authentification du Mac (`AgentModel.swift:406`, `AvanceAgentApp.swift:168`, #7) ; désappairage iPhone signé Face ID |
| **NETWORK-1** Trafic sécurisé | OK · C-02 | Tout après le handshake est chiffré et authentifié ; compteur strict anti-rejeu [T2] ; tailles fixes par type vérifiées avant déchiffrement [E6] |
| **NETWORK-2** Épinglage de l'identité | OK | Le pair est reconnu par sa clé publique enregistrée, jamais par l'identifiant BLE |
| **PLATFORM-1** IPC | OK (corrigé) | Notifications de session vérifiées par l'état réel (#12, PR 15) ; LaunchAgent utilisateur (limite D3) |
| **PLATFORM-2** WebViews | N/A | Aucune WebView |
| **PLATFORM-3** Interface | OK · C-01 | État « Mac injoignable » au lieu de « verrouillé » (#13) ; alerte si le réglage du mot de passe n'est pas « Immédiatement » (D6) ; QR affiché 60 s seulement |
| **CODE-1** Plateforme à jour | OK | iOS 17, macOS 14 |
| **CODE-2** Mises à jour | OK | Octet de version dans chaque trame et dans le QR, versions inconnues refusées |
| **CODE-3** Composants sûrs | OK · Limite | Aucune dépendance externe ; API privée `SACLockScreenImmediate` chargée par `dlopen`, avec repli (limite D6 déclarée) |
| **CODE-4** Validation des entrées | OK | `Frame.decode` (`WireFormat.swift:153`), QR (préfixe, longueur, clé valide), réassemblage borné à 512 octets ; tests de fuzzing [E6] |
| **RESILIENCE-1** Intégrité de la plateforme | N/A (justifié) | Pas de détection de jailbreak : un iPhone modifié par son propriétaire ne donne rien de plus contre son propre Mac |
| **RESILIENCE-2** Anti-tampering | Limite | Hardened Runtime activé côté Mac, pas de sandbox (nécessaire pour `pmset` et `sysadminctl`) ; agent tué = limite D3 |
| **RESILIENCE-3** Anti-analyse statique | N/A (justifié) | Code ouvert ; la sécurité repose sur les clés, pas sur le secret du code |
| **RESILIENCE-4** Anti-analyse dynamique | N/A (justifié) | Même raison |
| **PRIVACY-1** Accès minimal | OK · C-06 | Bluetooth, caméra (QR), Face ID ; aucune localisation, aucun réseau |
| **PRIVACY-2** Pas d'identification | Limite | UUID de service fixe : révèle « un utilisateur de ProxiLock », pas l'appareil (I1, `BLEConstants.swift`) |
| **PRIVACY-3** Transparence | OK | Textes d'usage Bluetooth, caméra, Face ID ; journal visible à l'écran |
| **PRIVACY-4** Contrôle | OK | Le désappairage efface les clés des deux côtés |

## Limites déjà déclarées (hors constats)

S3 relais BLE · S5 iPhone oublié près du Mac · E3 clé de présence sans biométrie · D3 `kill -9` de l'agent · D6 API privée de verrouillage · I1 UUID fixe · pause non signée et non notifiée à l'iPhone (`docs/ecarts-architecture.md`).

## Constats de la red team J3 rattachés à MASVS

| Issue | Menace | MASVS | Sévérité | Réponse |
|---|---|---|---|---|
| #6 | D6 | RESILIENCE | Haute | Corrigée (PR 15) |
| #7 | D3 | AUTH-3 | Haute | Corrigée (PR 15) |
| #8 | E7 | RESILIENCE | Haute | Corrigée (PR 16) |
| #9 | E7 | RESILIENCE | Moyenne | App Nap désactivé (PR 16) ; test matériel du 14/12 : verrouillage en 11-12 s ; longue durée fenêtre fermée non vérifiée |
| #12 | E4 | PLATFORM-1 | Moyenne | Corrigée (PR 15) |
| #13 | D3 | PLATFORM-3 | Haute | Corrigée (PR 15) |
