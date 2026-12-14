import CryptoKit
import Foundation

// [S4] Audit J4, constat C-01 (#25) : un tiers qui voit le QR pendant ses 60 s peut répondre
// avant l'iPhone légitime. Le QR seul ne suffit donc pas : après le handshake d'appairage,
// le Mac et l'iPhone affichent un code de 6 chiffres tiré du transcript (qui contient les
// clés d'identité et éphémères des deux côtés). Un autre iPhone fait un autre handshake,
// donc affiche un autre code. L'iPhone affiche le code, l'utilisatrice le tape sur le Mac
// (comme le « passkey » Bluetooth) : un tiers qui a seulement vu l'écran du Mac ne peut pas
// le connaître, et il devrait être au clavier du Mac pour le taper.

/// Code de vérification affiché des deux côtés, ex. « 482 913 ».
public enum PairingCode {
    static let label = Data("ios-avance v1 pairing code".utf8)

    public static func make(transcriptHash: Data) -> String {
        let digest = Array(SHA256.hash(data: label + transcriptHash))
        let value = digest.prefix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) } % 1_000_000
        let digits = String(value)
        let padded = String(repeating: "0", count: 6 - digits.count) + digits
        return "\(padded.prefix(3)) \(padded.suffix(3))"
    }
}

/// Côté Mac : iPhone qui a réussi le handshake d'appairage, en attente du code tapé par
/// l'utilisatrice. Valable 60 s, 3 essais ; rien n'est enregistré avant le bon code.
/// `code` ne doit pas être affiché sur le Mac : il sert seulement à la comparaison.
public final class PendingPairing {
    public static let validity: TimeInterval = 60
    public static let maxAttempts = 3

    public let code: String
    private var phone: PairedPhone?
    private let createdAt: TimeInterval
    private let clock: any Clock
    private var attempts = 0

    public init(phone: PairedPhone, transcriptHash: Data, clock: any Clock) {
        self.phone = phone
        self.code = PairingCode.make(transcriptHash: transcriptHash)
        self.clock = clock
        self.createdAt = clock.now()
    }

    /// Horloge qui recule = expiré, comme pour le QR.
    public var isExpired: Bool {
        let elapsed = clock.now() - createdAt
        return elapsed < 0 || elapsed >= Self.validity
    }

    /// Vrai après un refus, une confirmation ou 3 codes faux.
    public var isCancelled: Bool { phone == nil }

    /// Code tapé sur le Mac (espaces ignorés). Bon code : renvoie l'iPhone à enregistrer.
    /// Mauvais code : `codeMismatch` ; au 3e, l'appairage est annulé.
    public func confirm(enteredCode: String) throws -> PairedPhone {
        guard let current = phone else { throw PairingError.alreadyUsed }
        guard !isExpired else { phone = nil; throw PairingError.expired }
        let typed = enteredCode.filter { !$0.isWhitespace }
        let expected = code.filter { !$0.isWhitespace }
        guard typed.count == expected.count, Data(typed.utf8) == Data(expected.utf8) else {
            attempts += 1
            if attempts >= Self.maxAttempts { phone = nil }
            throw PairingError.codeMismatch
        }
        phone = nil
        return current
    }

    /// Codes différents ou appairage annulé.
    public func reject() {
        phone = nil
    }
}
