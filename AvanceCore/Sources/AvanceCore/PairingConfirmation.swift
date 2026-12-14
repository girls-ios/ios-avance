import CryptoKit
import Foundation

// [S4] Audit J4, constat C-01 (#25) : un tiers qui voit le QR pendant ses 60 s peut répondre
// avant l'iPhone légitime. Le QR seul ne suffit donc pas : après le handshake d'appairage,
// le Mac et l'iPhone affichent un code de 6 chiffres tiré du transcript (qui contient les
// clés d'identité et éphémères des deux côtés). Un autre iPhone fait un autre handshake,
// donc affiche un autre code. Le Mac n'enregistre l'iPhone qu'après confirmation.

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

/// Côté Mac : iPhone qui a réussi le handshake d'appairage, en attente de la confirmation
/// de l'utilisatrice. Valable 60 s, une seule fois ; rien n'est enregistré avant `confirm()`.
public final class PendingPairing {
    public static let validity: TimeInterval = 60

    public let code: String
    private var phone: PairedPhone?
    private let createdAt: TimeInterval
    private let clock: any Clock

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

    /// Les codes sont identiques : renvoie l'iPhone à enregistrer.
    public func confirm() throws -> PairedPhone {
        guard let current = phone else { throw PairingError.alreadyUsed }
        phone = nil
        guard !isExpired else { throw PairingError.expired }
        return current
    }

    /// Codes différents ou appairage annulé.
    public func reject() {
        phone = nil
    }
}
