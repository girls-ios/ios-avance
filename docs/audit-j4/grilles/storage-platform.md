# Grille MASVS-STORAGE + MASVS-PLATFORM · Amina SERRANO

Projet audité : `<nom>` · version `<étiquette/commit>` · menaces STRIDE concernées : `<IDs>`

## MASVS-STORAGE-1 · Stockage sûr des données sensibles

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| ST1 | Clés, secrets, identité du pair dans le Keychain, pas dans `UserDefaults`, un plist ou un fichier | `grep -rn "UserDefaults\|write(to:\|FileManager" .` | | |
| ST2 | Classe Keychain `…ThisDeviceOnly` (pas de sauvegarde iCloud ni migration vers un autre appareil) | `grep -rn "kSecAttrAccessible" .` | | |
| ST3 | Pas de `kSecAttrAccessibleAlways` ni `kSecAttrSynchronizable = true` | idem | | |
| ST4 | Côté ordinateur : où sont gardées la clé de l'iPhone et la config ? Un autre processus de l'utilisateur peut-il la remplacer ? | Lire le stockage macOS ; test : modifier le fichier | | |
| ST5 | Fichiers éventuels avec protection `.complete` ou `completeUntilFirstUserAuthentication` | Chercher `FileProtectionType` | | |

## MASVS-STORAGE-2 · Pas de fuite de données sensibles

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| SL1 | Journaux sans clé, défi, secret, clair déchiffré | `grep -rn "print(\|NSLog\|os_log\|Logger" .` puis Console.app pendant un appairage | | |
| SL2 | Pas de secret dans le presse-papier | `grep -rn "UIPasteboard\|NSPasteboard" .` | | |
| SL3 | Sauvegarde iTunes/Finder de l'iPhone : aucune clé récupérable | Sauvegarde locale non chiffrée + inspection, si le temps le permet | | |
| SL4 | QR d'appairage : pas conservé en image ni en fichier après usage | Lire la génération du QR | | |

## MASVS-PLATFORM-1 · IPC

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| P1 | URL schemes / Universal Links : un lien externe ne peut pas déclencher appairage ou désappairage | `CFBundleURLTypes`, `onOpenURL` | | |
| P2 | macOS : notifications distribuées, XPC, sockets locaux, AppleScript : l'agent ne croit pas un message d'un autre processus sans vérifier | `grep -rn "DistributedNotificationCenter\|NSXPC\|NSAppleScript" .` | | |
| P3 | LaunchAgent / fichiers de config modifiables par l'utilisateur : un remplacement désactive-t-il la protection sans alerte ? | Lire le plist et les scripts | | |

## MASVS-PLATFORM-2 · WebViews

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| W1 | Présence de `WKWebView` ; si oui, JavaScript et contenu local maîtrisés | `grep -rn "WKWebView\|UIWebView" .` | | |

## MASVS-PLATFORM-3 · Interface utilisateur

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| U1 | Aperçu multitâche : pas de QR ou secret visible dans la capture du sélecteur d'apps | Test : ouvrir le QR, passer au sélecteur | | |
| U2 | L'état affiché correspond à l'état réel (« protégé », « verrouillé ») ; pas d'état rassurant faux | Test : tuer l'agent, couper le BLE | | |
| U3 | Permissions demandées avec une explication (`NSBluetoothAlwaysUsageDescription`, caméra, Face ID) et seulement celles utiles | `Info.plist` | | |
| U4 | Alertes de sécurité visibles (réglage du mot de passe macOS, agent arrêté) | Test | | |

## Synthèse des domaines

STORAGE : `<conforme / failles>` · PLATFORM : `<conforme / failles>` · temps passé : `<h>`
