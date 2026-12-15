<p align="center"><img src="images/proxilock-icon.png" width="128" alt="Icône ProxiLock"></p>

# Guide d'utilisation de ProxiLock

ProxiLock verrouille votre Mac quand votre iPhone s'éloigne. L'app iPhone **ProxiLock** prouve sa présence en Bluetooth, l'agent Mac **ProxiLock Agent** verrouille la session dès que l'iPhone ne répond plus.

ProxiLock ne déverrouille jamais le Mac : au retour, vous tapez votre mot de passe comme d'habitude. Le pire cas est un verrouillage manqué, jamais un déverrouillage.

## 1. Ce qu'il faut

- Un iPhone (iOS 17 ou plus) avec Face ID ou Touch ID et un code configuré.
- Un Mac (macOS 14 ou plus) avec le Bluetooth.
- Xcode 16 ou plus et un compte Apple (le compte gratuit suffit).

## 2. Installer

1. Ouvrir `Avance.xcodeproj` dans Xcode. Le projet garde son nom technique d'origine : les cibles s'appellent `Avance` (iPhone) et `AvanceAgent` (Mac), mais les apps s'affichent sous le nom ProxiLock.
2. Pour chaque cible, onglet **Signing & Capabilities** : choisir votre équipe et, si besoin, un Bundle Identifier à vous (ex. `fr.m2.avance.ios.<prenom>`).
3. **iPhone** : schéma `Avance`, votre iPhone branché comme destination, ⌘R. La première fois : Réglages > Général > VPN et gestion de l'appareil > faire confiance au développeur. Avec un compte gratuit, l'app expire au bout de 7 jours : réinstallez-la la veille d'une démo.
4. **Mac** : schéma `AvanceAgent`, destination `My Mac`, ⌘R. La fenêtre ProxiLock Agent s'ouvre et un cadenas apparaît dans la barre de menus.
5. Autoriser le Bluetooth sur les deux appareils, et la caméra sur l'iPhone, quand le système le demande.

### Fenêtre du trousseau sur le Mac

L'agent n'est pas signé par un certificat Apple payant. Après chaque recompilation, macOS demande l'accès au trousseau pour les clés de ProxiLock. Tapez le mot de passe de la session et cliquez sur **Toujours autoriser** (Always Allow). Si vous cliquez sur Refuser, l'agent ne retrouve pas ses clés et il faut appairer de nouveau.

Conseil pour une démo : ne recompilez pas l'agent juste avant, la fenêtre reviendrait.

### Réglage indispensable sur le Mac

Réglages Système > Écran verrouillé > « Exiger le mot de passe après la mise en veille de l'écran » = **Immédiatement**. Sans ce réglage, le verrouillage n'a pas d'effet ; l'agent le signale dans son journal.

### Relance automatique (facultatif)

Pour que l'agent redémarre seul s'il est arrêté : copier `AvanceAgent.app` dans `/Applications`, puis lancer `./scripts/install-launchagent.sh` depuis le dossier du dépôt. `./scripts/uninstall-launchagent.sh` l'enlève.

## 3. Appairer l'iPhone et le Mac

À faire une seule fois, avec les deux appareils côte à côte.

1. **Mac** : dans la fenêtre ProxiLock Agent, cliquer sur **Afficher un QR d'appairage**. Le QR est valable 60 s et ne sert qu'une fois.
2. **iPhone** : ouvrir ProxiLock, toucher **Scanner le QR du Mac**, valider Face ID, viser le QR.
3. **iPhone** : laisser l'app ouverte près du Mac. La connexion Bluetooth et l'échange de clés se font seuls.
4. **iPhone** : un **code de 6 chiffres** s'affiche, valable 60 s.
5. **Mac** : taper ce code dans le champ « Tapez le code affiché sur votre iPhone » puis **Valider**. Vous avez 3 essais ; au-delà, l'appairage est annulé et il faut recommencer au point 1.
6. **iPhone** : toucher **C'est tapé sur le Mac**. Les deux apps passent à l'état **Présent**.

Si aucun code n'apparaît sur votre iPhone alors que le Mac en attend un, cliquez sur **Annuler** : un autre iPhone a répondu au QR.

## 4. Au quotidien

Gardez l'iPhone sur vous. L'app peut rester en arrière-plan, iPhone verrouillé dans la poche. Toutes les 2 s, le Mac envoie un défi chiffré et l'iPhone répond.

| État (Mac) | Ce que ça veut dire | Ce qui se passe |
|---|---|---|
| **Présent** | L'iPhone répond aux défis | Rien, vous travaillez normalement |
| **Doute** | 2 défis sans réponse, ou iPhone trop loin (signal sous -80 dBm) | Le Mac attend 10 s ; si l'iPhone répond 3 fois de suite, retour à Présent |
| **Verrouillé** | 10 s de Doute sans retour de l'iPhone | La session du Mac est verrouillée ; au retour, tapez votre mot de passe |
| **En pause** | Vous avez suspendu la protection | Aucun verrouillage automatique jusqu'à la fin de la pause |

En pratique, le Mac se verrouille environ 15 s après votre départ. Après un déverrouillage, l'agent laisse 15 s à l'iPhone pour se reconnecter avant de recompter.

Sur l'iPhone, l'écran principal montre aussi l'état du Mac : **Mac verrouillé**, **Mac en cours de verrouillage** ou **Mac injoignable** (lien coupé sans verrouillage : vérifiez que l'agent tourne).

Si vous quittez l'app iPhone de force, le Mac ne reçoit plus de réponse et se verrouille : c'est voulu.

## 5. Mettre en pause

Pour s'absenter sans verrouiller (par exemple pendant une présentation), dans la fenêtre de l'agent ou le menu du cadenas :

1. **Pause…** puis choisir une durée : 5, 10, 15, 25 ou 30 minutes (30 au plus).
2. macOS demande votre **mot de passe** (ou Touch ID). Sans lui, pas de pause.
3. La protection reprend seule à la fin. Pour la reprendre avant : **Arrêter la pause** (pas de mot de passe, car cela rend le Mac plus sûr).

## 6. Désappairer et quitter

- **Depuis l'iPhone** : toucher **Désappairer** et valider Face ID. Le Mac oublie l'iPhone.
- **Depuis le Mac** : **Désappairer l'iPhone…** ; le mot de passe du Mac est demandé.
- **Quitter l'agent** : menu du cadenas > **Quitter (mot de passe)…**. Sans authentification, l'agent reste ouvert, car un agent arrêté ne verrouille plus rien.

## 7. En cas de problème

| Symptôme | Que faire |
|---|---|
| L'iPhone reste « En attente du Mac » | Vérifier le Bluetooth des deux côtés, rapprocher les appareils, relancer l'agent Mac |
| Le code tapé est refusé | Retaper le code exact affiché sur l'iPhone (les espaces sont ignorés) ; après 3 échecs, refaire l'appairage |
| Le QR a expiré | En afficher un nouveau : chaque QR vaut 60 s et une seule utilisation |
| Le Mac est en Doute alors que l'iPhone est à côté | Ouvrir l'app iPhone une fois ; vérifier que le Bluetooth de l'iPhone est autorisé pour ProxiLock (Réglages > ProxiLock > Bluetooth) |
| Le Mac ne se verrouille pas vraiment | Vérifier le réglage « Exiger le mot de passe… Immédiatement » (section 2) et lire le journal de l'agent |
| Fenêtre du trousseau après une recompilation | Mot de passe de la session, puis **Toujours autoriser** |
| L'app iPhone ne s'ouvre plus | Compte gratuit : l'app a expiré après 7 jours, la réinstaller depuis Xcode |

Chaque app a un **Journal** en bas de son écran : c'est la première chose à regarder en cas de doute.
