# Audit MASVS (J4)

Audit interne de notre projet avec la grille OWASP MASVS v2 (8 domaines, 24 contrôles), en boîte blanche. Auditrice : Christina LOPES. Rendu du rapport : 15 décembre 2026.

- **Version auditée** : `main` au commit `d79a4397` (étiquette `audit-j4`). Les commits suivants ne touchent que la documentation.
- **Grille de travail** : [`grille-masvs.md`](grille-masvs.md). Chaque contrôle a un résultat et une preuve (`fichier:ligne`).
- **Rapport** : onglet « Audit MASVS (J4) » du dossier sécurité, exporté en PDF.
- **Constats** : une issue GitHub par constat (modèle « Constat d'audit J4 », label `audit J4`), avec sévérité, domaine MASVS et ID STRIDE. Un constat absent du STRIDE reçoit un nouvel ID.

Sévérités (décision J4-3) : **Critique** = déverrouille le Mac ou simule la présence sans l'iPhone ; **Haute** = verrouillage manqué ou en plus de 15 s, fuite de clé ou de secret ; **Moyenne** = fuite d'information, déni de service réversible ; **Basse** = durcissement. Critique et Haute sont corrigées avant la soutenance.

Correctifs : un test qui échoue d'abord, puis la PR ; réponse dans l'issue : corrigée, acceptée (limite documentée) ou contestée.
