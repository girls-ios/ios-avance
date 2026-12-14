import AppKit
import AvanceCore
import CryptoKit
import Foundation
import LocalAuthentication
import os

/// Cœur de l'agent macOS : appairage, handshake, boucle de défi toutes les 2 s,
/// machine de présence et verrouillage. Tout s'exécute sur la file principale.
final class AgentModel: ObservableObject {
    @Published private(set) var presence: PresenceState?
    @Published private(set) var isPaired = false
    @Published private(set) var isConnected = false
    @Published private(set) var isSecured = false
    @Published private(set) var lastRSSI: Int?
    @Published private(set) var qrString: String?
    /// [S4] #25 : vrai pendant qu'on attend le code affiché sur l'iPhone, tapé sur le Mac.
    @Published private(set) var isAwaitingPairingCode = false
    /// Message après un code faux (essais restants).
    @Published private(set) var pairingCodeError: String?
    @Published private(set) var warnings: [String] = []
    @Published private(set) var hardwareBacked = IdentityKeys.hasSecureEnclave

    private enum Account {
        static let identity = "mac.identity"
        static let phoneIdentity = "mac.peer.phone.identity"
        static let phoneBiometric = "mac.peer.phone.biometric"
    }

    private let config = PresenceConfig.default
    private let clock = SystemClock()
    private let ble = CentralService()
    private var identity: IdentitySigner?
    private var phone: PairedPhone?
    private var offer: PairingOffer?
    private var pendingPairing: PendingPairing?
    private var pendingTimer: Timer?
    private var handshake: MacHandshake?
    private var channel: SecureChannel?
    private var machine: PresenceMachine?
    private var tracker = ChallengeTracker()
    /// [D6][E4] Relance le verrouillage tant qu'il ne prend pas, filtre les fausses notifications.
    private var lockGuard = LockGuard()
    private var timer: Timer?
    private var qrTimer: Timer?
    /// [D6] #9 : empêche App Nap de ralentir ou regrouper les timers de l'agent quand sa
    /// fenêtre est cachée (défis toutes les 2 s, échéance de Doute). N'empêche pas la mise
    /// en veille du Mac. À confirmer par le test matériel de l'issue #9.
    private let appNapGuard = ProcessInfo.processInfo.beginActivity(
        options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
        reason: "Surveillance de présence de l'iPhone (verrouillage automatique)"
    )

    init() {
        ble.onReady = { [weak self] in self?.connectionReady() }
        ble.onDisconnect = { [weak self] in self?.connectionLost() }
        ble.onFrame = { [weak self] data in self?.receive(data) }
        ble.onRSSI = { [weak self] rssi in self?.lastRSSI = rssi }

        do {
            identity = try IdentityKeys.loadOrCreate(account: Account.identity, protection: .identity)
        } catch {
            warnings.append("Clé d'identité du Mac impossible à créer : \(error.localizedDescription)")
            journal("Avertissement : clé d'identité du Mac impossible à créer (\(error.localizedDescription))")
        }
        if let id = try? PeerKeys.load(account: Account.phoneIdentity),
           let bio = try? PeerKeys.load(account: Account.phoneBiometric) {
            phone = PairedPhone(identityKey: id, biometricKey: bio)
        }
        isPaired = phone != nil
        // [I5] Audit J4, C-05 et C-04 : ces deux cas affaiblissent la protection des clés, on les montre.
        if !IdentityKeys.hasSecureEnclave {
            warnings.append("Pas de Secure Enclave sur ce Mac : la clé d'identité est logicielle, stockée dans le trousseau.")
            journal("Avertissement : pas de Secure Enclave, clé d'identité logicielle dans le trousseau (C-05)")
        }
        if KeychainStore.usesLegacyKeychain {
            warnings.append("Trousseau historique utilisé (app non signée ?) : d'autres programmes de la session peuvent demander l'accès aux clés.")
            journal("Avertissement : trousseau historique utilisé, d'autres programmes peuvent demander l'accès aux clés (C-04)")
        }
        journal("Démarrage : clé du Mac \(IdentityKeys.hasSecureEnclave ? "en Secure Enclave" : "logicielle"), \(isPaired ? "iPhone déjà appairé" : "aucun iPhone appairé")")

        observeScreenLock()
        runStartupChecks()
        if isPaired { startMonitoring() }
    }

    // MARK: - Appairage

    /// Nouvelle offre : QR valable 60 s, affiché dans la fenêtre d'appairage.
    func showPairingQR() {
        guard let identity else { return }
        let offer = PairingOffer(macIdentityKey: identity.publicKey, clock: clock)
        self.offer = offer
        qrString = offer.qrString
        journal("Appairage : nouveau QR affiché (valable 60 s)")
        qrTimer?.invalidate()
        qrTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            let next = self.offer?.qrString // nil dès l'expiration ou l'usage [I6]
            if self.qrString != nil, next == nil, !self.isPaired { journal("Appairage : QR expiré ou utilisé") }
            self.qrString = next
        }
        ble.start()
    }

    func cancelPairing() {
        offer = nil
        qrString = nil
        qrTimer?.invalidate()
        if !isPaired { ble.stop() }
    }

    /// [S4] #25 : rien n'est enregistré tant que l'utilisatrice n'a pas confirmé que le code
    /// du Mac est celui de son iPhone. Sans réponse en 60 s, l'appairage est abandonné.
    private func awaitConfirmation(_ newPhone: PairedPhone, transcriptHash: Data) {
        let pending = PendingPairing(phone: newPhone, transcriptHash: transcriptHash, clock: clock)
        pendingPairing = pending
        isAwaitingPairingCode = true
        pairingCodeError = nil
        qrString = nil
        qrTimer?.invalidate()
        journal("Appairage : en attente du code de l'iPhone, à taper sur le Mac")
        pendingTimer?.invalidate()
        pendingTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, let pending = self.pendingPairing, pending.isExpired else { return }
            journal("Appairage : pas de code en 60 s, abandonné")
            self.rejectPairing()
        }
    }

    /// Code tapé sur le Mac. Bon code : l'iPhone est enregistré. Faux : nouvel essai,
    /// jusqu'à 3 ; ensuite (ou délai dépassé) l'appairage est abandonné.
    func submitPairingCode(_ entered: String) {
        guard let pending = pendingPairing else { return }
        do {
            let phone = try pending.confirm(enteredCode: entered)
            clearPendingPairing()
            savePairing(phone)
        } catch PairingError.codeMismatch where !pending.isCancelled {
            journal("Appairage : code faux")
            pairingCodeError = "Code faux. Recopiez le code affiché sur l'iPhone."
        } catch {
            journal("Appairage : code refusé (\(error)), iPhone non enregistré")
            clearPendingPairing()
            dropPairingSession()
        }
    }

    /// Bouton « Annuler », ou délai dépassé : l'iPhone qui a répondu est écarté.
    func rejectPairing() {
        guard let pending = pendingPairing else { return }
        pending.reject()
        clearPendingPairing()
        journal("Appairage : refusé, iPhone non enregistré")
        dropPairingSession()
    }

    private func clearPendingPairing() {
        pendingPairing = nil
        isAwaitingPairingCode = false
        pairingCodeError = nil
        pendingTimer?.invalidate()
        pendingTimer = nil
    }

    private func dropPairingSession() {
        endSession()
        ble.dropCurrent(ignoreFor: 30)
        cancelPairing()
    }

    private func savePairing(_ newPhone: PairedPhone) {
        do {
            try PeerKeys.save(newPhone.identityKey, account: Account.phoneIdentity)
            try PeerKeys.save(newPhone.biometricKey, account: Account.phoneBiometric)
        } catch {
            warnings.append("Appairage non enregistré : \(error.localizedDescription)")
            journal("Avertissement : appairage non enregistré (\(error.localizedDescription))")
        }
        phone = newPhone
        isPaired = true
        journal("Appairage : réussi, iPhone enregistré")
        cancelPairing()
        startMonitoring()
    }

    // MARK: - Connexion et handshake

    private func connectionReady() {
        isConnected = true
        guard let identity else { return }
        let mode: MacHandshake.Mode
        if let offer, offer.qrString != nil {
            mode = .pairing(offer)
        } else if let phone {
            mode = .paired(phone)
        } else {
            journal("Handshake : aucun QR actif ni iPhone appairé, déconnexion")
            ble.dropCurrent(ignoreFor: 5)
            return
        }
        let hs = MacHandshake(identity: identity, mode: mode)
        guard let initFrame = try? hs.initFrame() else { return }
        handshake = hs
        if case .pairing = mode {
            journal("Handshake : début (mode appairage)")
        } else {
            journal("Handshake : début (iPhone connu)")
        }
        ble.send(initFrame.encoded())
    }

    static func describe(_ state: PresenceState) -> String {
        switch state {
        case .present: return "Présent"
        case .doubt: return "Doute"
        case .locked: return "Verrouillé"
        case .paused: return "En pause"
        }
    }

    private func connectionLost() {
        isConnected = false
        if pendingPairing != nil {
            journal("Appairage : lien perdu avant confirmation")
            rejectPairing()
        }
        endSession()
        if tracker.cancel() { record(.challengeMissed) }
    }

    private func endSession() {
        channel?.close()
        channel = nil
        handshake = nil
        isSecured = false
    }

    private func receive(_ data: Data) {
        let frame: Frame
        do {
            frame = try Frame.decode(data)
        } catch {
            journal("Trame reçue invalide (\(error)), ignorée") // [E6]
            return
        }
        if frame.type != .challengeResponse { journal("Trame reçue : \(frame.type)") }

        switch frame.type {
        case .handshakeResponse, .pairingResponse:
            handleResponse(frame)
        case .challengeResponse:
            handleChallengeResponse(frame)
        case .unpairRequest:
            handleUnpairRequest(frame)
        default:
            return
        }
    }

    private func handleResponse(_ frame: Frame) {
        guard let hs = handshake else {
            journal("Handshake : réponse reçue sans handshake en cours, ignorée")
            return
        }
        handshake = nil
        do {
            let result = try hs.handle(frame)
            channel = SecureChannel(keys: result.keys)
            isSecured = true
            journal("Handshake : réussi, canal chiffré ouvert")
            ble.send(result.finish.encoded())
            // L'iPhone vient de se reconnecter : il apprend tout de suite l'état réel de la session.
            sendMacState(ScreenLocker.isSessionLocked() ? .locked : .unlocked)
            if let newPhone = result.newlyPaired { awaitConfirmation(newPhone, transcriptHash: result.keys.transcriptHash) }
        } catch {
            // Imposteur, mauvaise clé, QR expiré ou déjà utilisé : on coupe et on cherche ailleurs.
            journal("Handshake : refusé (\(error)), iPhone ignoré 30 s")
            if case .pairing(_)? = error as? HandshakeError { qrString = nil }
            ble.dropCurrent(ignoreFor: 30)
        }
    }

    private func handleChallengeResponse(_ frame: Frame) {
        guard let channel else { return }
        let now = clock.now()
        guard let echo = try? channel.open(frame) else {
            // Déchiffrement raté = défi manqué [T1].
            if tracker.cancel() { record(.challengeMissed) }
            return
        }
        if tracker.verify(echo, now: now) {
            record(.challengeAnswered(rssi: lastRSSI))
        } else {
            record(.challengeMissed) // mauvais écho ou hors délai [S1]
        }
    }

    private func handleUnpairRequest(_ frame: Frame) {
        guard let channel, let phone, let signature = try? channel.open(frame) else { return }
        guard UnpairRequest.verify(signature: signature, transcriptHash: channel.transcriptHash,
                                   biometricKey: phone.biometricKey) else {
            journal("Désappairage refusé : signature Face ID invalide")
            return
        }
        journal("Désappairage demandé par l'iPhone (Face ID vérifié)")
        forgetPhone()
    }

    // MARK: - Boucle de présence

    private func startMonitoring() {
        machine = PresenceMachine(config: config, now: clock.now())
        presence = machine?.state
        ble.start()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: config.challengeInterval, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer?.tolerance = 0.1
    }

    private func stopMonitoring() {
        timer?.invalidate()
        timer = nil
        machine = nil
        presence = nil
        lockGuard.reset()
    }

    private func tick() {
        let now = clock.now()
        enforceLock(now: now)
        if tracker.expire(now: now) { record(.challengeMissed) }

        guard let channel, channel.isOpen else {
            _ = tracker.cancel()
            record(.challengeMissed) // pas de canal = iPhone absent ou app iOS tuée [D4]
            record(.tick)
            return
        }
        let challenge = tracker.issue(now: now)
        guard let frame = try? channel.seal(.challenge, challenge) else {
            _ = tracker.cancel()
            record(.challengeMissed)
            record(.tick)
            return
        }
        ble.send(frame.encoded())
        ble.readRSSI()
        // Délai de réponse de 1 s, vérifié sans attendre le tick suivant (E7).
        DispatchQueue.main.asyncAfter(deadline: .now() + config.responseDeadline) { [weak self] in
            guard let self else { return }
            if self.tracker.expire(now: self.clock.now()) { self.record(.challengeMissed) }
            self.record(.tick)
        }
        record(.tick)
    }

    private func record(_ event: PresenceEvent) {
        guard var machine else { return }
        let mustLock = machine.handle(event, now: clock.now())
        self.machine = machine
        if presence != machine.state {
            journal("Présence : \(Self.describe(machine.state))")
            announceDoubtChange(from: presence, to: machine.state)
            presence = machine.state
        }
        if mustLock {
            journal("Verrouillage du Mac")
            ScreenLocker.lock()
            lockGuard.lockRequested(now: clock.now())
        }
    }

    /// [D3] #13 : prévient l'iPhone quand le Mac entre en Doute ou en sort. Lors d'un départ
    /// normal, l'iPhone reçoit « doute » avant la coupure du lien ; un agent tué ne peut rien
    /// envoyer, et l'iPhone affiche alors « Mac injoignable » au lieu de « verrouillé ».
    private func announceDoubtChange(from old: PresenceState?, to new: PresenceState) {
        guard !ScreenLocker.isSessionLocked() else { return }
        switch (old, new) {
        case (.present?, .doubt):
            sendMacState(.doubt)
        case (.doubt?, .present):
            sendMacState(.unlocked)
        default:
            break
        }
    }

    /// [D6] #6 : tant que la session n'a pas été vue verrouillée, on relance le verrouillage
    /// à chaque tick (toutes les 3 s au plus), sans jamais abandonner, et on alerte une fois.
    private func enforceLock(now: TimeInterval) {
        let actions = lockGuard.observe(sessionLocked: ScreenLocker.isSessionLocked(), now: now)
        if actions.contains(.relock) {
            journal("Verrouillage non constaté : nouvelle tentative")
            ScreenLocker.lock()
        }
        if actions.contains(.userUnlocked) {
            journal("Session de nouveau ouverte par l'utilisateur (constaté au tick)")
            record(.screenUnlockedByUser)
            sendMacState(.unlocked)
        }
        if actions.contains(.alert) {
            journal("Verrouillage toujours sans effet : alerte affichée (D6)")
            warnings.append("Le verrouillage ne prend pas : l'agent réessaie toutes les 3 s. Verrouillez à la main (⌃⌘Q) et envoyez le journal (D6).")
        }
    }

    // MARK: - Session macOS

    private func observeScreenLock() {
        let center = DistributedNotificationCenter.default()
        center.addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main
        ) { [weak self] _ in
            // [E4] #12 : n'importe quel processus peut publier cette notification. On ne la
            // croit que si la session est vraiment ouverte et a d'abord été vue verrouillée.
            // Petit délai : laisser à macOS le temps de mettre à jour l'état de la session.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                guard let self else { return }
                guard self.lockGuard.acceptUserUnlock(sessionLocked: ScreenLocker.isSessionLocked()) else {
                    journal("Notification « session déverrouillée » ignorée : état réel incohérent (E4)")
                    return
                }
                self.record(.screenUnlockedByUser)
                self.sendMacState(.unlocked)
            }
        }
        // Tout verrouillage, par l'agent, par ⌃⌘Q ou par inactivité.
        center.addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                guard let self else { return }
                // [E4] #12 : jamais « verrouillé » à l'iPhone si la session est en fait ouverte.
                guard ScreenLocker.isSessionLocked() else {
                    journal("Notification « session verrouillée » ignorée : la session est ouverte (E4)")
                    return
                }
                _ = self.lockGuard.observe(sessionLocked: true, now: self.clock.now()) // confirme le verrouillage
                self.sendMacState(.locked)
            }
        }
    }

    /// Informe l'iPhone de l'état de la session, s'il est connecté (sinon rien : il le saura
    /// au prochain handshake). Information d'affichage seulement côté iPhone.
    private func sendMacState(_ state: MacLockState) {
        guard let channel, channel.isOpen, let frame = try? channel.seal(.macState, state.plaintext) else { return }
        ble.send(frame.encoded())
        let label: String
        switch state {
        case .locked: label = "verrouillé"
        case .unlocked: label = "déverrouillé"
        case .doubt: label = "doute"
        }
        journal("État envoyé à l'iPhone : \(label)")
    }

    // MARK: - Pause et désappairage locaux (mot de passe macOS)

    /// Durées de pause proposées, en minutes. Jamais plus de 30 [D1] (la machine borne aussi).
    static let pauseChoices = [5, 10, 15, 25, 30]

    /// [D1] Pause de 30 min au plus, après authentification de l'utilisateur du Mac.
    func pause(minutes: Int = 30) {
        let duration = min(TimeInterval(minutes) * 60, config.maxPause)
        authenticate(reason: "suspendre le verrouillage automatique pendant \(minutes) minutes") { [weak self] in
            guard let self else { return }
            journal("Pause demandée : \(minutes) min")
            self.record(.pause(duration))
        }
    }

    /// Arrête la pause tout de suite. Sens sûr (la protection reprend) : pas d'authentification.
    func resumeProtection() {
        guard case .paused = presence else { return }
        journal("Pause arrêtée par l'utilisateur : la protection reprend")
        record(.resume)
    }

    func unpairLocally() {
        authenticate(reason: "désappairer l'iPhone") { [weak self] in self?.forgetPhone() }
    }

    private func forgetPhone() {
        endSession()
        stopMonitoring()
        ble.stop()
        try? KeychainStore.delete(account: Account.phoneIdentity)
        try? KeychainStore.delete(account: Account.phoneBiometric)
        phone = nil
        isPaired = false
    }

    private func authenticate(reason: String, then action: @escaping () -> Void) {
        let context = LAContext()
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { ok, _ in
            guard ok else { return }
            DispatchQueue.main.async(execute: action)
        }
    }

    // MARK: - Contrôles au démarrage

    private func runStartupChecks() {
        DispatchQueue.global(qos: .utility).async {
            var found: [String] = []
            switch ScreenLocker.passwordDelay() {
            case .immediate: break
            case .delayed(let delay):
                found.append("Le mot de passe n'est exigé qu'après \(delay) : réglez-le sur « Immédiatement » (D6).")
            case .off:
                found.append("Aucun mot de passe n'est exigé après la veille : le verrouillage serait sans effet (D6).")
            case .unknown:
                // Récent macOS : `sysadminctl -screenLock status` ne répond plus rien sans
                // session administrateur interactive. Pas d'avertissement : LockGuard vérifie de
                // toute façon que la session est vraiment verrouillée après chaque verrouillage (D6).
                DispatchQueue.main.async {
                    journal("Contrôle D6 : réglage du mot de passe illisible sur ce macOS, à vérifier dans Réglages > Écran verrouillé (« Immédiatement »)")
                }
            }
            if ScreenLocker.idleLockEnabled() == false {
                found.append("Aucun verrouillage par inactivité : activez la veille de l'écran ou l'économiseur (S5).")
            }
            DispatchQueue.main.async {
                self.warnings += found
                found.forEach { journal("Contrôle : \($0)") }
                if found.isEmpty { journal("Contrôle : réglages de verrouillage corrects") }
            }
        }
    }
}
