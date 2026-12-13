import Foundation

// Ce que l'iPhone sait de la protection du Mac (red team J3, issue #13, menace D3).
//
// Avant : tout lien perdu affichait « Mac probablement verrouillé », y compris quand
// l'agent Mac venait d'être tué (le Mac reste alors ouvert sans protection).
//
// Règle : quand l'iPhone s'éloigne, le Mac passe en Doute avant que le lien BLE tombe
// (signal faible ou défis manqués) et l'annonce par une trame macState « doute ».
// Un agent tué, lui, ne peut rien annoncer. Donc, à la perte du lien :
// - dernier état annoncé « verrouillé » : Mac verrouillé, confirmé ;
// - dernier état annoncé « doute »      : verrouillage en cours, attendu ;
// - sinon (« déverrouillé » ou rien)    : Mac injoignable, protection peut-être coupée,
//                                         alerte locale sur l'iPhone.
// Un faux positif (lien coupé net, sans Doute) produit une alerte de trop, jamais un
// faux « verrouillé ». Logique pure : l'app iOS fournit l'heure et les événements.

public enum MacProtection: Equatable, Sendable {
    /// Lien établi, rien à signaler.
    case connected
    /// Lien perdu juste après une annonce de Doute : le Mac se verrouille seul.
    case lockExpected(since: TimeInterval)
    /// Le Mac a annoncé que sa session est verrouillée.
    case locked(since: TimeInterval)
    /// Lien perdu sans annonce préalable : agent tué, Bluetooth coupé, pause, plantage…
    case unreachable(since: TimeInterval)
}

public struct MacWatch: Sendable {
    public private(set) var protection: MacProtection = .connected
    public private(set) var lastAnnounced: MacLockState?

    public init() {}

    /// Trame macState reçue et authentifiée sur le canal chiffré.
    public mutating func announced(_ state: MacLockState, now: TimeInterval) {
        lastAnnounced = state
        switch state {
        case .locked:
            if case .locked = protection { return } // garde l'heure du premier verrouillage
            protection = .locked(since: now)
        case .doubt, .unlocked:
            protection = .connected
        }
    }

    /// Le lien BLE est tombé pendant une session chiffrée. Renvoie true s'il faut alerter.
    @discardableResult
    public mutating func linkLost(now: TimeInterval) -> Bool {
        switch protection {
        case .locked, .lockExpected, .unreachable:
            return false // déjà renseigné, pas de deuxième alerte
        case .connected:
            break
        }
        switch lastAnnounced {
        case .locked?:
            protection = .locked(since: now)
            return false
        case .doubt?:
            protection = .lockExpected(since: now)
            return false
        case .unlocked?, nil:
            protection = .unreachable(since: now)
            return true
        }
    }

    /// Nouveau handshake réussi : le Mac renvoie aussitôt l'état réel de sa session.
    /// Un « verrouillé » reste affiché jusqu'à ce que le Mac annonce le contraire.
    public mutating func linkRestored() {
        lastAnnounced = nil
        if case .locked = protection { return }
        protection = .connected
    }

    /// Désappairage.
    public mutating func reset() {
        self = MacWatch()
    }
}
