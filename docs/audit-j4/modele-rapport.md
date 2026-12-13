# Modèle de rapport d'audit croisé (J4)

Un seul modèle pour les deux sens : le rapport d'audit d'un groupe sur l'autre, et le rapport de correctifs du groupe audité. Copier ce fichier, remplacer les `<…>`, supprimer les consignes en italique.

---

# Rapport d'audit · `<nom du projet audité>`

`<Groupe auditeur>` sur `<groupe audité>` · version `<étiquette + commit>` · du `<date>` au `<date>`

## 1. Synthèse

_Une page au plus. Le lecteur doit savoir en 30 secondes si l'app tient sa promesse de sécurité._

| Critique | Haute | Moyenne | Basse | Total |
|---|---|---|---|---|
| `<n>` | `<n>` | `<n>` | `<n>` | `<n>` |

**Conclusion** : `<2 à 4 phrases : la promesse centrale tient-elle ? les failles qui comptent le plus ; ce qui est solide>`

## 2. Périmètre et méthode

- **Version auditée** : `<dépôt, étiquette, commit>`
- **Type** : boîte blanche (code + dossier sécurité) `<+ séance encadrée le …>`
- **Référentiel** : OWASP MASVS v2, 8 domaines, 24 contrôles ; STRIDE du groupe audité pour cibler les attaques
- **Durée** : `<n demi-journées>`
- **Hors périmètre** : `<repris du kit d'audit>`
- **Limites déclarées par le groupe audité** : `<IDs et un mot chacune ; dire si on les conteste>`

| Auditrice | Domaines MASVS |
|---|---|
| `<nom>` | `<domaines>` |

## 3. Failles

_Une ligne par faille, triées par sévérité puis par ID. Chaque faille a son issue GitHub. La preuve doit permettre à n'importe qui de reproduire._

| ID | Titre | MASVS | Menace | Sévérité | Preuve | Recommandation | Issue | Statut |
|---|---|---|---|---|---|---|---|---|
| `F-01` | `<ce qui ne va pas, en une phrase>` | `<ex. MASVS-NETWORK-1>` | `<ID STRIDE, ou « nouveau »>` | `<Critique/Haute/Moyenne/Basse>` | `<étapes courtes, ou « annexe A1 »>` | `<correctif proposé>` | `<lien>` | `<ouverte / corrigée / acceptée / contestée>` |

Sévérités :

| Sévérité | Définition |
|---|---|
| Critique | Contourne la protection principale (pour nous : déverrouille le Mac, ou simule la présence sans l'iPhone) |
| Haute | La protection échoue ou arrive trop tard (pour nous : verrouillage manqué ou en plus de 15 s), fuite d'une clé ou d'un secret |
| Moyenne | Fuite d'information, déni de service réversible |
| Basse | Durcissement, bonne pratique non suivie sans impact démontré |

## 4. Couverture MASVS

_Les 8 domaines, même sans faille, pour montrer qu'ils ont été examinés. « Non applicable » doit être justifié._

| Domaine | Contrôles examinés | Résultat | Failles | Auditrice |
|---|---|---|---|---|
| MASVS-STORAGE | 1, 2 | `<conforme / failles / non applicable : pourquoi>` | `<IDs>` | `<nom>` |
| MASVS-CRYPTO | 1, 2 | | | |
| MASVS-AUTH | 1, 2, 3 | | | |
| MASVS-NETWORK | 1, 2 | | | |
| MASVS-PLATFORM | 1, 2, 3 | | | |
| MASVS-CODE | 1, 2, 3, 4 | | | |
| MASVS-RESILIENCE | 1, 2, 3, 4 | | | |
| MASVS-PRIVACY | 1, 2, 3, 4 | | | |

## 5. Points solides

_Facultatif, 3 à 5 puces : ce qui a résisté aux attaques. Utile au groupe audité pour la soutenance._

## Annexes

_Une annexe par preuve longue : captures, commandes, extraits de code (fichier:ligne à l'étiquette auditée), vidéos._

### A1 · `<F-01 titre>`

---

# Variante : rapport de correctifs du groupe audité

Même document, avec trois colonnes de plus dans le tableau des failles, et la synthèse qui compte les réponses.

| ID | Titre | MASVS | Menace | Sévérité | Issue | Réponse | PR | Test qui prouve |
|---|---|---|---|---|---|---|---|---|
| `F-01` | | | | | `<lien>` | `<corrigée / acceptée / contestée>` + justification | `<lien PR>` | `<NomDuTest>` ou `<fiche manuelle>` |

- **Corrigée** : un test qui échouait avant le correctif et passe après, PR relue selon nos règles, revérifiée par l'auditrice si possible.
- **Acceptée** : la limite est ajoutée au dossier sécurité (STRIDE + matrice) avec ce qui reste derrière.
- **Contestée** : justification technique ; la sévérité finale est notée des deux points de vue.

Une faille absente de notre STRIDE reçoit un **nouvel ID** (on ne réutilise jamais un ancien) et la matrice menaces → tests est mise à jour.
