import AvanceCore
import CryptoKit
import Foundation
import LocalAuthentication
import os
import UserNotifications

/// Logique de l'app iOS : appairage, handshake, réponse aux défis, désappairage.
/// Tout s'exécute sur la file principale (callbacks BLE et UI).
final class PhoneModel: ObservableObject {
    enum Status: Equatable {
        case unpaired
        case waitingForMac
        case handshaking
        case secured
    }

    @Published private(set) var status: Status = .unpaired
    @Published private(set) var isPaired = false
    @Published private(set) var lastChallengeAt: Date?
    /// [D3] #13 : protection du Mac vue de l'iPhone (verrouillé, verrouillage attendu,
    /// injoignable). Règles dans `MacWatch` (AvanceCore). Heures en secondes depuis 1970.
    @Published private(set) var macProtection: MacProtection = .connected
    @Published private(set) var hardwareBacked = IdentityKeys.hasSecureEnclave
    @Published private(set) var isPairingPending = false
    @Published var errorMessage: String?
    /// [S4] #25 : code à comparer avec celui du Mac juste après l'appairage.
    @Published var pairingCode: String?

    private enum Account {
        static let identity = "phone.identity"
        static let biometric = "phone.biometric"
        static let macIdentity = "phone.peer.mac"
    }

    private let ble = PeripheralService()
    private var macIdentity: P256.Signing.PublicKey?
    /// QR scanné, en attente du premier handshake avec le Mac.
    /// [E1] C-03 : la clé Face ID est gardée avec le contexte LocalAuthentication déjà validé
    /// par Face ID : sa signature dans le handshake prouve au Mac que Face ID a été passé.
    private var pendingPairing: (payload: PairingPayload, biometric: IdentitySigner)?
    private var handshake: PhoneHandshake?
    private var channel: SecureChannel?
    private var macWatch = MacWatch()

    init() {
        ble.onFrame = { [weak self] data in self?.receive(data) }
        ble.onCentralChange = { [weak self] connected in self?.centralChanged(connected) }

        macIdentity = try? PeerKeys.load(account: Account.macIdentity)
        isPaired = macIdentity != nil
        if isPaired {
            status = .waitingForMac
            ble.start()
        }
        // [D3] Autorisation des notifications locales (alerte « Mac injoignable »).
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    // MARK: - Appairage

    /// Appelé avec le texte du QR. Face ID d'abord, puis création des clés et attente du Mac.
    func startPairing(qrString: String) {
        let payload: PairingPayload
        do {
            payload = try PairingPayload(qrString: qrString)
        } catch {
            journal("Appairage : QR refusé (\(error))")
            errorMessage = "Ce QR n'est pas un QR d'appairage ProxiLock."
            return
        }
        journal("Appairage : QR lu, demande Face ID")

        let context = LAContext()
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                               localizedReason: "Confirmer l'appairage avec ce Mac") { ok, _ in
            DispatchQueue.main.async {
                guard ok else {
                    journal("Appairage : Face ID refusé")
                    self.errorMessage = "Face ID requis pour appairer."
                    return
                }
                journal("Appairage : Face ID accepté")
                self.completePairingSetup(payload, context: context)
            }
        }
    }

    private func completePairingSetup(_ payload: PairingPayload, context: LAContext) {
        do {
            // Repart de zéro : un ancien appairage est remplacé.
            try? IdentityKeys.delete(account: Account.identity)
            try? IdentityKeys.delete(account: Account.biometric)
            let identity = try IdentityKeys.loadOrCreate(account: Account.identity, protection: .identity)
            let bio = try IdentityKeys.loadOrCreate(account: Account.biometric, protection: .biometric, context: context)
            _ = identity
            pendingPairing = (payload, bio)
            hardwareBacked = IdentityKeys.hasSecureEnclave
            isPairingPending = true
            journal("Appairage : clés créées \(hardwareBacked ? "en Secure Enclave" : "en logiciel"), attente du Mac")
            status = .waitingForMac
            ble.start()
        } catch {
            journal("Appairage : création des clés impossible (\(error))")
            errorMessage = "Création des clés impossible (\(error.localizedDescription))."
        }
    }

    // MARK: - BLE

    /// Abandonne un appairage en attente (QR expiré côté Mac, mauvais Mac…).
    func cancelPairing() {
        pendingPairing = nil
        isPairingPending = false
        handshake = nil
        if !isPaired {
            ble.stop()
            status = .unpaired
        }
        journal("Appairage : annulé")
    }

    private func centralChanged(_ connected: Bool) {
        // [D3] #13 : lien perdu pendant une session sécurisée. Verrouillage attendu seulement
        // si le Mac avait annoncé sa Doute ; sinon l'agent a peut-être disparu : alerte.
        if !connected, status == .secured, isPaired {
            let alert = macWatch.linkLost(now: Date().timeIntervalSince1970)
            macProtection = macWatch.protection
            switch macWatch.protection {
            case .lockExpected: journal("Lien perdu après la Doute du Mac : verrouillage attendu")
            case .locked: journal("Lien perdu, Mac déjà verrouillé")
            case .unreachable: journal("Lien perdu sans Doute annoncée : Mac injoignable, protection peut-être coupée")
            case .connected: break
            }
            if alert { notifyMacUnreachable() }
        }
        // Chaque connexion est une nouvelle session : on oublie l'ancien canal.
        channel?.close()
        channel = nil
        handshake = nil
        status = (isPaired || pendingPairing != nil) ? (connected ? .handshaking : .waitingForMac) : .unpaired
    }

    private func receive(_ data: Data) {
        let frame: Frame
        do {
            frame = try Frame.decode(data)
        } catch {
            journal("Trame reçue invalide (\(error)), ignorée") // [E6]
            return
        }
        if frame.type != .challenge { journal("Trame reçue : \(frame.type)") }

        switch frame.type {
        case .handshakeInit: handleInit(frame)
        case .handshakeFinish: handleFinish(frame)
        case .challenge: handleChallenge(frame)
        case .macState: handleMacState(frame)
        default: return // types que l'iPhone ne reçoit jamais
        }
    }

    private func handleInit(_ frame: Frame) {
        channel?.close()
        channel = nil
        do {
            let identity = try IdentityKeys.loadOrCreate(account: Account.identity, protection: .identity)
            let mode: PhoneHandshake.Mode
            if let pendingPairing {
                mode = .pairing(pendingPairing.payload, biometric: pendingPairing.biometric)
            } else if let macIdentity {
                mode = .paired(macIdentity: macIdentity)
            } else {
                journal("Handshake : ni appairage en cours ni Mac connu, ignoré")
                return
            }
            let hs = PhoneHandshake(identity: identity, mode: mode)
            let started = Date()
            let response = try hs.respond(to: frame)
            let ms = Int(Date().timeIntervalSince(started) * 1000)
            handshake = hs
            status = .handshaking
            journal("Handshake : réponse prête en \(ms) ms (\(response.type), \(response.encoded().count) octets)")
            ble.send(response.encoded())
        } catch {
            // Ex. signature Face ID refusée : contexte Face ID expiré, rescanner le QR.
            journal("Handshake : réponse impossible (\(error)), rescanner le QR si ça se répète")
        }
    }

    private func handleFinish(_ frame: Frame) {
        guard let hs = handshake else {
            journal("Handshake : fin reçue sans handshake en cours, ignorée")
            return
        }
        handshake = nil
        do {
            let keys = try hs.finish(frame)
            if let pairing = pendingPairing {
                // La signature du Mac a été vérifiée avec la clé du QR [S4] : on l'enregistre.
                try PeerKeys.save(pairing.payload.macIdentityKey, account: Account.macIdentity)
                macIdentity = pairing.payload.macIdentityKey
                pendingPairing = nil
                isPairingPending = false
                isPaired = true
                pairingCode = PairingCode.make(transcriptHash: keys.transcriptHash)
                journal("Appairage : réussi, code affiché pour confirmation sur le Mac")
            }
            channel = SecureChannel(keys: keys)
            status = .secured
            macWatch.linkRestored()
            macProtection = macWatch.protection
            journal("Handshake : réussi, canal chiffré ouvert")
        } catch {
            // Mauvais Mac ou attaque : pas de canal, donc aucune réponse aux défis [S2].
            journal("Handshake : signature du Mac invalide (\(error)), aucune réponse aux défis")
        }
    }

    private func handleChallenge(_ frame: Frame) {
        // [S2] Pas de canal authentifié = pas de réponse.
        guard let channel else { return }
        do {
            let challenge = try channel.open(frame)
            let echo = try channel.seal(.challengeResponse, challenge)
            ble.send(echo.encoded())
            lastChallengeAt = Date()
        } catch {
            // Rejeu, altération, mauvaise session : ignoré [T1][T2].
        }
    }

    /// État annoncé par le Mac. N'a qu'un effet d'affichage.
    private func handleMacState(_ frame: Frame) {
        guard let channel, let plaintext = try? channel.open(frame),
              let state = try? MacLockState(plaintext: plaintext) else { return } // [T1][T2][E6]
        let wasLocked: Bool
        if case .locked = macWatch.protection { wasLocked = true } else { wasLocked = false }
        macWatch.announced(state, now: Date().timeIntervalSince1970)
        macProtection = macWatch.protection
        switch state {
        case .locked: if !wasLocked { journal("Mac : session verrouillée") }
        case .doubt: journal("Mac : en Doute, verrouillage dans 10 s si l'iPhone ne revient pas")
        case .unlocked: if wasLocked { journal("Mac : session déverrouillée") }
        }
    }

    /// [D3] #13 : alerte locale, visible même app en arrière-plan.
    private func notifyMacUnreachable() {
        let content = UNMutableNotificationContent()
        content.title = "Mac injoignable"
        content.body = "Le lien est coupé sans que le Mac ait commencé à se verrouiller. L'agent a peut-être été arrêté : vérifiez votre Mac."
        content.sound = .default
        let request = UNNotificationRequest(identifier: "mac-unreachable", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    // MARK: - Désappairage (Face ID)

    func unpair() {
        let context = LAContext()
        context.localizedReason = "Désappairer ce Mac"
        let transcript = channel?.transcriptHash
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                // La signature déclenche Face ID : c'est la preuve demandée par le Mac.
                let bio = try IdentityKeys.loadOrCreate(account: Account.biometric, protection: .biometric, context: context)
                var signature: Data?
                if let transcript {
                    signature = try bio.signature(for: UnpairRequest.signedData(transcriptHash: transcript)).rawRepresentation
                } else {
                    _ = try bio.signature(for: Data("ios-avance v1 local unpair".utf8))
                }
                DispatchQueue.main.async { self.finishUnpair(signature: signature) }
            } catch {
                DispatchQueue.main.async { self.errorMessage = "Face ID requis pour désappairer." }
            }
        }
    }

    private func finishUnpair(signature: Data?) {
        if let signature, let channel, let frame = try? channel.seal(.unpairRequest, signature) {
            ble.send(frame.encoded())
        }
        // Laisse le temps à la notification de partir avant de couper le BLE.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            self.channel?.close()
            self.channel = nil
            self.handshake = nil
            self.pendingPairing = nil
            self.macIdentity = nil
            try? KeychainStore.delete(account: Account.macIdentity)
            try? IdentityKeys.delete(account: Account.identity)
            try? IdentityKeys.delete(account: Account.biometric)
            self.ble.stop()
            self.isPairingPending = false
            self.macWatch.reset()
            self.macProtection = self.macWatch.protection
            journal("Désappairage : clés et Mac effacés")
            self.isPaired = false
            self.pairingCode = nil
            self.status = .unpaired
        }
    }
}
