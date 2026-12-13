# Journal des prompts commenté

Livrable obligatoire du projet : chaque usage d'IA a une entrée, et une personne de l'équipe la commente. Le commentaire humain, ce sont les champs **Gardé / rejeté**, **Pourquoi** et **Relu par**. L'IA ne les remplit jamais.

## Fichiers

| Semaine | Fichier | Contenu |
|---|---|---|
| S47 (16 au 22 nov.) | [2026-S47.md](2026-S47.md) | Cadrage J1 et STRIDE, architecture J2, plans J3 à J5 |
| S48 (23 au 29 nov.) | [2026-S48.md](2026-S48.md) | Code du MVP, débogage de l'appairage BLE, document d'explication BLE |
| S49 (30 nov. au 6 déc.) | aucun | Aucun usage d'IA enregistré cette semaine (_à confirmer par l'équipe_) |
| S50 (7 au 13 déc.) | [2026-S50.md](2026-S50.md) | Verrouillage D6, trame macState, import GitHub, point d'avancement, CODEOWNERS, red team J3, kit d'audit J4, préparation de la soutenance |
| S50 (7 au 13 déc.) | [2026-S50-tests.md](2026-S50-tests.md) | Tests unitaires du handshake, du canal et de la présence |

Une semaine suivante a son propre fichier `AAAA-Sxx.md`. Une PR qui a servi d'une IA ajoute son entrée dans la même PR (voir le modèle de PR).

## Comment commenter une entrée

1. Lire ce que l'IA a produit (fichiers ou onglet du dossier cités dans l'entrée).
2. **Gardé / rejeté** : ce qui a été gardé tel quel, modifié ou rejeté, fichier par fichier ou choix par choix.
3. **Pourquoi** : la raison technique, en citant l'identifiant de menace quand il y en a un. Un « gardé » sans raison ne compte pas comme commentaire.
4. **Relu par** : son nom. Pas l'autrice de l'entrée.

## Entrées encore à commenter (au 13 décembre 2026)

Proposition de répartition : chacune commente des entrées qu'elle n'a pas produites, en priorité sur son module.

| Fichier | Entrée | Relectrice proposée |
|---|---|---|
| 2026-S47.md | Relecture du modèle STRIDE et dossier J1 | Hajar KHETTOU |
| 2026-S47.md | Jalon 2 : architecture et choix crypto | Rawane OUFFA |
| 2026-S47.md | Plans des jalons 3, 4 et 5 | Lyna MEDJEDOUB |
| 2026-S48.md | Débogage de l'appairage (champs vides) | Amina SERRANO |
| 2026-S48.md | Document d'explication de la connexion BLE | Amina SERRANO |
| 2026-S48.md | Reste du MVP : fichiers non encore gardés (Fragmentation, BLEConstants, apps, projet Xcode) | Amina (iOS), Lyna (macOS), Rawane (Fragmentation, BLEConstants) |
| 2026-S50-tests.md | Tests du handshake, du canal et de la présence | Rawane OUFFA |
| 2026-S50.md | Verrouillage non effectif (D6) | Lyna MEDJEDOUB |
| 2026-S50.md | Indication « Mac probablement verrouillé » | Amina SERRANO |
| 2026-S50.md | Trame macState | Rawane OUFFA |
| 2026-S50.md | Red team #6 et #12 (LockGuard) | Rawane OUFFA |
| 2026-S50.md | Red team #13 (MacWatch) | Rawane OUFFA |
| 2026-S50.md | Red team #7 (Quitter) | Lyna MEDJEDOUB |
| 2026-S50.md | Red team #8 et #9 (grâce de 15 s, App Nap) | Rawane OUFFA |
| 2026-S50.md | Kit d'audit croisé J4 et grilles MASVS | Amina SERRANO |
| 2026-S50.md | Import GitHub (PR 1) | Hajar KHETTOU |
| 2026-S50.md | Point d'avancement et tests matériel | Hajar KHETTOU |
| 2026-S50.md | Organisation GitHub et CODEOWNERS | Rawane OUFFA |
| 2026-S50.md | Écarts dossier / code (prompt à compléter) | Hajar KHETTOU complète, Christina relit |
| 2026-S50.md | Journal et préparation de la soutenance | Lyna MEDJEDOUB |

Les entrées de l'audit croisé J4 et de la suite du red team sont ajoutées par les personnes qui mènent ces travaux.
