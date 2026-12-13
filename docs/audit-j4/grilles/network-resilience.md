# Grille MASVS-NETWORK + MASVS-RESILIENCE · Rawane OUFFA

Projet audité : `<nom>` · version `<étiquette/commit>` · menaces STRIDE concernées : `<IDs>`

## MASVS-NETWORK-1 · Trafic sécurisé

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| N1 | Tout message après l'appairage passe par le canal chiffré et authentifié ; aucun message sensible en clair | Lister les types de messages ; observer avec LightBlue / Wireshark | | |
| N2 | Anti-rejeu : compteur strict ou nonce par message, refus des doublons et des retours en arrière | Lire la réception | | |
| N3 | Wi-Fi local : TLS 1.2+ ou canal applicatif équivalent ; pas d'`NSAllowsArbitraryLoads` ni de validation de certificat désactivée | `Info.plist` (ATS), `grep -rn "URLSessionDelegate\|didReceive challenge\|NWProtocolTLS" .` | | |
| N4 | BLE : caractéristiques sensibles non lisibles/écrivables sans le canal ; pas d'info utile dans l'annonce (nom, identifiant fixe) | LightBlue sur un 2e téléphone | | |
| N5 | Taille et type des messages vérifiés avant déchiffrement / allocation | Lire le parseur | | |

## MASVS-NETWORK-2 · Épinglage de l'identité

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| NP1 | Le pair est reconnu par sa clé publique enregistrée à l'appairage (épinglage), pas par un nom, une adresse IP ou un UUID BLE | Lire la vérification d'identité | | |
| NP2 | Homme du milieu à l'appairage : un attaquant entre les deux ne peut pas substituer sa clé | Lire l'appairage ; test si possible | | |

## MASVS-RESILIENCE-1 à 4 · Résistance

Dans ce sujet, la résilience utile est surtout : **la protection survit-elle aux pannes, aux coupures et aux manipulations locales ?** Les mesures anti-jailbreak ou anti-débogueur sont à noter, mais leur absence est au plus Basse.

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| R1 | Échec sûr : perte du lien, message invalide, erreur crypto → verrouillage, jamais maintien de la présence | Lire les chemins d'erreur ; test : couper le Bluetooth de l'iPhone | | |
| R2 | Agent tué (`kill -9`, Quitter) : relance automatique et/ou alerte | Test | | |
| R3 | Verrouillage effectif vérifié (session réellement verrouillée, pas seulement écran éteint) ; relance si échec | Test avec réglage « mot de passe après 5 min » | | |
| R4 | Veille, App Nap, iOS qui suspend l'app : le délai de verrouillage reste celui annoncé | Test chronométré | | |
| R5 | Fenêtres de grâce (démarrage, reconnexion) : durée et justification | Lire les constantes | | |
| R6 | Relais / distance : ce qu'ils mesurent (RSSI, délai) et si leur limite est déclarée | Lire + STRIDE | | |
| R7 | Intégrité de la plateforme (jailbreak), anti-tampering, anti-analyse : présents ? (RESILIENCE-1 à 4 au sens strict) | Lecture | | |

## Tests dynamiques

| # | Attaque | Résultat attendu sûr | Résultat | Preuve |
|---|---|---|---|---|
| ND1 | Rejouer une réponse de présence capturée | Rejetée | | |
| ND2 | Modifier la longueur d'un message (trop court, trop long) | Rejeté sans plantage | | |
| ND3 | Couper le lien pendant 5 s puis rétablir | Verrouillage ou reprise selon leur spécification | | |

## Synthèse des domaines

NETWORK : `<conforme / failles>` · RESILIENCE : `<conforme / failles>` · temps passé : `<h>`
