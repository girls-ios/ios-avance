# Grille MASVS-CRYPTO · Hajar KHETTOU

Projet audité : `<nom>` · version `<étiquette/commit>` · menaces STRIDE concernées : `<IDs>`

## MASVS-CRYPTO-1 · Cryptographie actuelle et forte, bien utilisée

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| C1 | Seulement des primitives actuelles : AES-GCM ou ChaCha20-Poly1305, P-256/Curve25519, SHA-256+, HKDF. Pas de MD5, SHA-1, DES, ECB, RSA < 2048 | `grep -rniE "md5\|sha1\|Insecure\|ECB\|kCCAlgorithmDES\|CC_MD5" .` | | |
| C2 | Aucune crypto maison (XOR, chiffrement « fait main », HMAC recodé) | Lire les fichiers crypto | | |
| C3 | Nonce AES-GCM jamais réutilisé avec la même clé (aléatoire 96 bits ou compteur strict) | Chercher `AES.GCM.Nonce(`, `seal(` | | |
| C4 | Aléa cryptographique : `SecRandomCopyBytes`, `SymmetricKey(size:)`, pas `arc4random`/`random()` pour des secrets | `grep -rn "random" .` | | |
| C5 | Échange de clés éphémère (ECDH à chaque session) → confidentialité persistante, comme le demande le sujet | Lire le handshake | | |
| C6 | Dérivation : HKDF avec sel/info distincts par usage et par sens ; pas la clé ECDH brute comme clé AES | Chercher `HKDF`, `sharedSecret` | | |
| C7 | Signature ECDSA vérifiée **avant** usage des données, sur un transcript qui lie les deux parties et la session | Lire la vérification | | |
| C8 | Comparaisons de MAC/jetons en temps constant ou déléguées à CryptoKit | Chercher `==` sur des `Data` sensibles | | |
| C9 | Données authentifiées (AAD) : en-têtes, type, compteur couverts | Lire le format des messages | | |

## MASVS-CRYPTO-2 · Gestion des clés

| # | Vérification | Comment | Résultat | Preuve |
|---|---|---|---|---|
| K1 | Aucune clé, secret ou mot de passe en dur | `grep -rniE "key\s*=\s*\"\|secret\|password\|BEGIN.*PRIVATE" .` | | |
| K2 | Clé d'identité iPhone dans la Secure Enclave (`SecureEnclave.P256`), non exportable | Lire le stockage des clés | | |
| K3 | Repli logiciel si pas de Secure Enclave : signalé, et justifié | Chercher `isAvailable` | | |
| K4 | Clés de session limitées dans le temps (rotation, ou nouvelle session à chaque connexion) | Lire le cycle de vie | | |
| K5 | Révocation : désappairer supprime vraiment les clés des deux côtés | Test : désappairer puis rejouer un handshake | | |
| K6 | Secret d'appairage (QR, code) : usage unique, expiration, effacé après usage | Lire l'appairage ; test : rescanner un QR expiré | | |
| K7 | Clés publiques du pair stockées de façon intègre (pas un fichier modifiable sans contrôle) | Lire où la clé du pair est gardée | | |

## Tests dynamiques

| # | Attaque | Résultat attendu sûr | Résultat | Preuve |
|---|---|---|---|---|
| CD1 | Modifier un octet d'un message chiffré capturé et le réinjecter | Rejeté (tag invalide), journalisé | | |
| CD2 | Rejouer un handshake capturé | Rejeté (éphémère + signature liée) | | |

## Synthèse du domaine

Résultat : `<conforme / failles F-xx>` · temps passé : `<h>`
