# Écarts entre le dossier (J1, J2) et le code du MVP

## Signature et horodatage
Le sujet prévoit des messages signés et horodatés. La poignée de main est signée avec les clés d'identité (ECDSA P-256). Les messages suivants ne sont pas signés un par un : ils sont chiffrés et authentifiés par AES-256-GCM avec des clés propres à la session. Ils ne portent pas d'horodatage : un compteur strictement croissant refuse les rejeux, et chaque défi aléatoire doit recevoir sa réponse en moins de 1 s.

## Pause (R1, D1)
J1 et J2 prévoient une pause signée par la clé Face ID. Le code demande l'authentification du Mac (mot de passe ou Touch ID), pour 30 min au plus. La pause n'a donc pas de signature vérifiable et l'iPhone n'est pas notifié.

## Confirmation à l'appairage (S4)
J2 prévoit une confirmation HMAC des deux côtés. Seul l'iPhone l'envoie. Le Mac est authentifié par sa signature, vérifiée avec la clé publique lue dans le QR.

## Menaces S1 et S3
S1 : signature à chaque poignée de main, puis réponse aux défis chiffrée dans la session. Pas de signature à chaque défi.
S3 : la détection de mouvement est retirée. Il reste le délai de réponse et le RSSI. Le relais reste un risque assumé.

## Limite ajoutée par l'audit J4 (D4, #26)
Un appareil BLE à portée qui s'abonne au service de l'iPhone coupe la session en cours : le Mac se verrouille. L'échec va du côté sûr ; le correctif (garder le canal tant que le nouvel appareil n'a pas réussi son handshake) est reporté après la soutenance.


## Autres points
- L'en-tête complet des trames est authentifié, ce qui est plus large que prévu en J2.
- Le renouvellement des clés toutes les 15 min est reporté après le MVP.
- L'effacement en mémoire des clés temporaires n'est pas garanti par Swift.
- App Nap (E7, #9) : désactivé dans le code (PR 16) ; verrouillage mesuré entre 11 et 12 s sur trois départs le 14/12 ; non vérifié après une longue période fenêtre fermée.
- Avertissements de l'agent (C-04, C-05, D6, S5) : retirés de la fenêtre (PR 40, 41) pour la démo, ils restent dans le journal de l'agent.
- Faux périphérique BLE (#43, audit J4 de RobAir) : le Mac peut retomber sur un appareil qui annonce notre UUID sans répondre ; échec du côté sûr (verrouillage), correctif après la soutenance.
- RSSI périmé (#44, audit J4 de RobAir) : la dernière mesure n'est jamais effacée et un RSSI absent compte comme un succès ; le défi en moins de 1 s reste actif, correctif après la soutenance.

## Verrouillage par une API privée (D6)
J1 et J2 excluent les API privées. Pour verrouiller, l'agent appelle `SACLockScreenImmediate` (login.framework, la fonction de ⌃⌘Q), chargée par `dlopen`, puis `pmset displaysleepnow` en repli : avec `pmset` seul, l'écran se mettait en veille sans verrouiller la session. Risque assumé : l'API n'est pas documentée et peut changer avec macOS. Parade : LockGuard vérifie l'état réel de la session et relance le verrouillage toutes les 3 s jusqu'à ce qu'il prenne, avec une alerte à 6 s.

## Trame macState (Mac → iPhone)
Absente de J2. Le Mac envoie à l'iPhone l'état de sa session (déverrouillé, verrouillé, en doute), chiffré dans le canal AES-GCM. C'est une information d'affichage : elle ne déclenche rien côté Mac et aucun chemin ne déverrouille. Toute valeur inconnue est rejetée.

## Agent tué pendant le doute (D3)
Quand l'iPhone s'éloigne, le Mac annonce « doute » avant de perdre le lien. Si un processus de la session tue l'agent (`kill -9`) entre cette annonce et le verrouillage, l'iPhone affiche « verrouillage attendu » sans alerte, alors que le Mac reste ouvert. Cas particulier de la limite D3 (agent tué par un attaquant déjà dans la session). Derrière : relance de l'agent par le LaunchAgent et verrouillage par inactivité de macOS.

Rédigé avec l'aide de Claude, relu par Hajar KHETTOU.
