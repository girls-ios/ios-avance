# Grilles de travail MASVS (audit de l'autre groupe)

Une grille par auditrice. Chacune couvre ses domaines MASVS v2 avec des vérifications concrètes adaptées à une app « iPhone équipement de sécurité » (canal local Wi-Fi ou BLE, Secure Enclave, Face ID, agent sur ordinateur).

| Grille | Domaines | Auditrice |
|---|---|---|
| [`crypto.md`](crypto.md) | CRYPTO | Hajar KHETTOU |
| [`auth.md`](auth.md) | AUTH + consolidation du rapport | Christina LOPES |
| [`storage-platform.md`](storage-platform.md) | STORAGE, PLATFORM | Amina SERRANO |
| [`network-resilience.md`](network-resilience.md) | NETWORK, RESILIENCE | Rawane OUFFA |
| [`privacy-code.md`](privacy-code.md) | PRIVACY, CODE | Lyna MEDJEDOUB |

Répartition reprise du tableau de l'onglet « Plan audit (J4) » du dossier : si elle change là-bas, changer ce tableau.

## Déroulé (2 demi-journées)

1. **Avant** (30 min chacune) : lire leur README, leur STRIDE et leurs limites déclarées. Noter dans sa grille les menaces STRIDE qui touchent ses domaines.
2. **Demi-journée 1, lecture du code** : remplir la colonne « Résultat » de chaque ligne. Une commande `grep` est proposée quand elle aide ; elle ne remplace pas la lecture.
3. **Demi-journée 2, tests dynamiques** : sur leurs appareils (séance encadrée) ou sur notre propre build de leur app. Prouver chaque faille suspectée.
4. **Après** : chaque faille prouvée devient une ligne `F-xx` (numéro donné par la consolidatrice), une issue chez eux si possible, et une entrée dans le rapport ([`../modele-rapport.md`](../modele-rapport.md)).

## Remplir une ligne

- **Résultat** : `OK` (vérifié, conforme), `Faille F-xx`, `Doute` (à prouver en dynamique), `N/A` + raison.
- **Preuve** : `fichier:ligne` à leur version auditée, commande, capture. Sans preuve reproductible, ce n'est pas une faille.
- **Sévérité** : grille commune (Critique = contourne la protection principale ; Haute = protection en échec ou en retard, fuite de clé ; Moyenne = fuite d'info, DoS réversible ; Basse = durcissement). Rapportée à **leur** promesse de sécurité, pas à la nôtre.

Règles d'engagement : uniquement leurs appareils pendant la séance, ou les nôtres ; aucune donnée réelle ; pas de radio hors de la salle ; on ne modifie pas leur dépôt.
