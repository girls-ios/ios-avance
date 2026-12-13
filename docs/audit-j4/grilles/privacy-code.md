# Grille MASVS-PRIVACY + MASVS-CODE · Lyna MEDJEDOUB

Projet audité : `<nom>` · version `<étiquette/commit>` · menaces STRIDE concernées : `<IDs>`

## MASVS-PRIVACY-1 · Accès minimal

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| PR1 | Permissions limitées à l'utile (Bluetooth, caméra pour le QR, Face ID) ; pas de localisation, contacts, micro | `Info.plist`, `grep -rn "CLLocationManager\|CNContact\|AVAudio" .` | | |
| PR2 | Modes d'arrière-plan justifiés (`UIBackgroundModes`) | `Info.plist` | | |

## MASVS-PRIVACY-2 · Pas d'identification de l'utilisateur

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| PR3 | Annonce BLE / Bonjour : pas d'identifiant fixe qui permet de suivre l'utilisateur (nom, UUID constant propre à l'appareil) | LightBlue / `dns-sd -B` sur 2 jours | | |
| PR4 | Aucune donnée envoyée hors des deux appareils (pas d'analytics, pas de serveur) | `grep -rn "URLSession\|http" .` | | |

## MASVS-PRIVACY-3 et 4 · Transparence et contrôle

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| PR5 | L'utilisateur sait ce qui est gardé (journaux, historique) et peut l'effacer | Parcourir l'UI | | |
| PR6 | Désappairer efface les données du pair des deux côtés | Test | | |
| PR7 | Journal d'événements : durée de conservation, contenu (heures de présence = donnée personnelle) | Lire | | |

## MASVS-CODE-1 · Plateforme à jour

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| CO1 | Version minimale iOS / macOS récente et cohérente avec les API utilisées | `IPHONEOS_DEPLOYMENT_TARGET`, `MACOSX_DEPLOYMENT_TARGET`, `Package.swift` | | |

## MASVS-CODE-2 · Mises à jour imposées

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| CO2 | Versionnage du protocole : un vieux client est-il refusé proprement ? | Chercher un champ version dans les messages | | |

## MASVS-CODE-3 · Composants sans vulnérabilité connue

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| CO3 | Dépendances listées et justifiées (SPM, CocoaPods) ; versions figées | `Package.resolved`, `Podfile.lock` | | |
| CO4 | Aucune dépendance avec vulnérabilité connue | Recherche GitHub Advisory par paquet | | |
| CO5 | API privées ou non documentées : listées et justifiées | `grep -rn "dlopen\|dlsym\|NSClassFromString" .` | | |

## MASVS-CODE-4 · Validation des entrées

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| CO6 | Tout message reçu est validé (taille, type, version) avant usage ; pas d'index hors limites | Lire le parseur | | |
| CO7 | Contenu du QR validé (préfixe, longueur, clé valide) ; un QR malveillant est refusé | Test : générer un QR modifié | | |
| CO8 | Pas de `try!`, `!` de force ou `fatalError` sur des données venues de l'extérieur | `grep -rn "try!\|fatalError\|as!" .` | | |
| CO9 | Tests automatisés des chemins de sécurité ; CI verte | Lancer leurs tests | | |
| CO10 | Règles IA du sujet : journal des prompts présent, revues dans l'historique Git | Lire le dépôt | | |

## Synthèse des domaines

PRIVACY : `<conforme / failles>` · CODE : `<conforme / failles>` · temps passé : `<h>`
