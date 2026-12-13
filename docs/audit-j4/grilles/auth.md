# Grille MASVS-AUTH + consolidation · Christina LOPES

Projet audité : `<nom>` · version `<étiquette/commit>` · menaces STRIDE concernées : `<IDs>`

## MASVS-AUTH-1 · Protocoles d'authentification et d'autorisation

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| A1 | Authentification mutuelle iPhone ↔ ordinateur à chaque session (signature des deux côtés, ou MAC avec clé d'appairage) | Lire le handshake | | |
| A2 | Appairage : un tiers à portée ne peut pas s'appairer à la place de l'iPhone (secret hors bande : QR, code affiché) | Test : tenter l'appairage depuis un 2e appareil | | |
| A3 | L'identité du pair est vérifiée contre la clé enregistrée à l'appairage, pas seulement « une signature valide » | Lire la vérification | | |
| A4 | Preuve de présence : défi aléatoire frais, réponse liée au défi et à la session, délai court | Lire la boucle de présence | | |
| A5 | Aucune commande sensible acceptée hors canal authentifié (verrouiller, déverrouiller, pause, désappairer) | Lister tous les types de messages et qui les accepte | | |

## MASVS-AUTH-2 · Authentification locale (Face ID)

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| L1 | Face ID lié à une clé (`SecAccessControl` + `biometryCurrentSet` ou `userPresence`), pas seulement un booléen `evaluatePolicy` contournable | `grep -rn "evaluatePolicy\|SecAccessControlCreateWithFlags" .` | | |
| L2 | Changement d'enrôlement Face ID → la clé devient inutilisable (`biometryCurrentSet`) | Lire les flags ; test : ajouter une apparence | | |
| L3 | Repli code de l'iPhone : volontaire et documenté | Lire la politique `LAPolicy` | | |
| L4 | `NSFaceIDUsageDescription` présent | `Info.plist` | | |

## MASVS-AUTH-3 · Opérations sensibles avec authentification supplémentaire

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| S1 | Appairage, désappairage, pause, changement de réglage de sécurité : Face ID côté iPhone ou mot de passe côté ordinateur | Parcourir l'UI des deux apps | | |
| S2 | Quitter l'agent / désactiver la protection exige une authentification | Test : menu Quitter, `launchctl unload` | | |
| S3 | **Aucun chemin de code ne déverrouille l'ordinateur** (ou, s'ils déverrouillent, c'est la cible n°1 de l'audit) | `grep -rniE "unlock\|password\|SACUnlock\|loginwindow" .` | | |

## Tests dynamiques

| # | Attaque | Résultat attendu sûr | Résultat | Preuve |
|---|---|---|---|---|
| AD1 | iPhone éloigné : chronométrer le verrouillage | Dans le délai qu'ils annoncent | | |
| AD2 | iPhone verrouillé laissé près de l'ordinateur | Comportement conforme à ce qu'ils déclarent | | |
| AD3 | Forcer la fermeture de l'app iOS | Verrouillage | | |

## Consolidation (après l'audit)

- [ ] Numéroter les failles `F-01…` par sévérité puis domaine, sans doublon entre grilles
- [ ] Harmoniser les sévérités (même grille pour toutes, rapportée à leur promesse)
- [ ] Remplir la couverture MASVS (8 domaines) du rapport, y compris les domaines sans faille
- [ ] Vérifier que chaque faille a une preuve reproductible et une issue chez eux
- [ ] Écrire la synthèse d'une page et l'envoyer à l'autre groupe
