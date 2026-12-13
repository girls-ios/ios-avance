import Foundation

// Garde du verrouillage (red team J3, issues #6 et #12).
//
// [D6] Une fois le verrouillage demandé par la machine de présence, l'agent n'abandonne
// jamais : tant que la session n'a pas été vue verrouillée, il relance le verrouillage
// toutes les `retryInterval` secondes, et alerte l'utilisateur une seule fois après
// `alertAfter` secondes. Avant, il s'arrêtait après la seconde tentative (#6).
//
// [E4] Les notifications « com.apple.screenIsLocked / screenIsUnlocked » peuvent être
// publiées par n'importe quel processus de l'utilisateur (#12). Un déverrouillage n'est
// donc cru que si la session est vraiment ouverte ET qu'elle a d'abord été vue verrouillée
// depuis l'ordre de verrouillage : seul l'utilisateur, avec son mot de passe, peut passer
// de l'une à l'autre.
//
// Logique pure, sans appel système : l'agent lui passe l'état réel de la session
// (`CGSSessionScreenIsLocked`) et exécute les actions renvoyées. Aucune action ne
// déverrouille [E2].

public struct LockGuardConfig: Equatable, Sendable {
    /// Délai minimal entre deux tentatives de verrouillage.
    public var retryInterval: TimeInterval = 3
    /// Session toujours ouverte après ce délai = alerte à l'utilisateur.
    public var alertAfter: TimeInterval = 6

    public init() {}
    public static let `default` = LockGuardConfig()
}

public struct LockGuardActions: OptionSet, Equatable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    /// Relancer le verrouillage maintenant.
    public static let relock = LockGuardActions(rawValue: 1 << 0)
    /// Prévenir l'utilisateur que le verrouillage ne prend pas (une seule fois par ordre).
    public static let alert = LockGuardActions(rawValue: 1 << 1)
    /// La session, vue verrouillée, est de nouveau ouverte : seul l'utilisateur a pu le faire.
    /// Filet si la notification de déverrouillage est perdue ou arrive trop tôt.
    public static let userUnlocked = LockGuardActions(rawValue: 1 << 2)
}

public enum LockGuardPhase: Equatable, Sendable {
    /// Aucun verrouillage en cours.
    case idle
    /// Verrouillage demandé, session pas encore vue verrouillée.
    case enforcing(since: TimeInterval, lastAttempt: TimeInterval, alerted: Bool)
    /// Session vue verrouillée depuis l'ordre : seul un vrai déverrouillage en sort.
    case confirmed
}

public struct LockGuard: Sendable {
    public let config: LockGuardConfig
    public private(set) var phase: LockGuardPhase = .idle

    public init(config: LockGuardConfig = .default) {
        self.config = config
    }

    /// La machine de présence vient de demander le verrouillage (premier essai déjà fait).
    public mutating func lockRequested(now: TimeInterval) {
        if case .confirmed = phase { return }
        if case .enforcing = phase { return }
        phase = .enforcing(since: now, lastAttempt: now, alerted: false)
    }

    /// À appeler à chaque tick avec l'état réel de la session.
    public mutating func observe(sessionLocked: Bool, now: TimeInterval) -> LockGuardActions {
        if case .confirmed = phase {
            guard !sessionLocked else { return [] }
            phase = .idle
            return .userUnlocked
        }
        guard case .enforcing(let since, let lastAttempt, let alerted) = phase else { return [] }
        if sessionLocked {
            phase = .confirmed
            return []
        }
        var actions: LockGuardActions = []
        var attempt = lastAttempt
        var didAlert = alerted
        // Horloge qui recule : on relance quand même, par prudence.
        if now - lastAttempt >= config.retryInterval || now < lastAttempt {
            actions.insert(.relock)
            attempt = now
        }
        if !alerted, now - since >= config.alertAfter || now < since {
            actions.insert(.alert)
            didAlert = true
        }
        phase = .enforcing(since: since, lastAttempt: attempt, alerted: didAlert)
        return actions
    }

    /// Une notification « session déverrouillée » est arrivée. Renvoie true si elle est
    /// crédible, et seulement dans ce cas l'agent la transmet à la machine de présence.
    public mutating func acceptUserUnlock(sessionLocked: Bool) -> Bool {
        if sessionLocked { return false } // fausse notification : la session est verrouillée
        switch phase {
        case .idle:
            return true // aucun verrouillage en cours : sans effet sur la sécurité
        case .enforcing:
            return false // jamais vue verrouillée : ce n'est pas l'utilisateur qui a déverrouillé
        case .confirmed:
            phase = .idle
            return true
        }
    }

    /// Désappairage ou arrêt de la surveillance.
    public mutating func reset() {
        phase = .idle
    }
}
