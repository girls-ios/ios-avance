import CryptoKit
import XCTest
@testable import AvanceCore

/// Tests de la confirmation d'appairage (audit J4, constat C-01, issue #25).
/// Menace couverte : S4, un tiers qui voit le QR et répond avant l'iPhone légitime.
/// L'iPhone affiche un code ; l'utilisatrice le tape sur le Mac, qui n'enregistre l'iPhone
/// que si le code tapé est le bon (comme le « passkey » Bluetooth).
final class PairingConfirmationTests: XCTestCase {

    private typealias T = TestSupport

    /// Appairage complet : renvoie le résultat côté Mac et les clés côté iPhone.
    private func pairingRun(_ d: T.Devices = T.Devices()) throws -> (mac: MacHandshake.Result, phone: SessionKeys) {
        let offer = PairingOffer(macIdentityKey: d.mac.publicKey, clock: ManualClock())
        let payload = try PairingPayload(qrString: try XCTUnwrap(offer.qrString))
        let mac = MacHandshake(identity: d.mac, mode: .pairing(offer))
        let phone = PhoneHandshake(identity: d.phone, mode: .pairing(payload, biometric: d.bio))
        let result = try mac.handle(try phone.respond(to: try mac.initFrame()))
        return (result, try phone.finish(result.finish))
    }

    // MARK: - Code affiché

    func testBothSidesShowTheSameCode() throws {
        let run = try pairingRun()
        XCTAssertEqual(PairingCode.make(transcriptHash: run.mac.keys.transcriptHash),
                       PairingCode.make(transcriptHash: run.phone.transcriptHash))
    }

    func testCodeIsSixDigitsInTwoGroups() {
        let code = PairingCode.make(transcriptHash: T.random(32))
        XCTAssertEqual(code.count, 7)
        XCTAssertEqual(Array(code)[3], " ")
        XCTAssertTrue(code.replacingOccurrences(of: " ", with: "").allSatisfy(\.isNumber))
    }

    func testCodeIsDeterministic() {
        let hash = T.random(32)
        XCTAssertEqual(PairingCode.make(transcriptHash: hash), PairingCode.make(transcriptHash: hash))
    }

    /// Le tiers fait son propre handshake : son transcript, donc son code, diffère de celui
    /// que montrerait l'iPhone légitime (sur 20 essais, au plus une collision par hasard).
    func testAnotherPhoneGetsAnotherCode() throws {
        var same = 0
        for _ in 0..<20 {
            let a = try pairingRun(), b = try pairingRun()
            if PairingCode.make(transcriptHash: a.mac.keys.transcriptHash)
                == PairingCode.make(transcriptHash: b.mac.keys.transcriptHash) { same += 1 }
        }
        XCTAssertLessThanOrEqual(same, 1)
    }

    // MARK: - Confirmation côté Mac

    func testPhoneIsReturnedOnlyAfterConfirmation() throws {
        let run = try pairingRun()
        let clock = ManualClock()
        let pending = PendingPairing(phone: try XCTUnwrap(run.mac.newlyPaired),
                                     transcriptHash: run.mac.keys.transcriptHash, clock: clock)
        XCTAssertEqual(pending.code, PairingCode.make(transcriptHash: run.phone.transcriptHash))
        clock.time += 30
        let phone = try pending.confirm(enteredCode: pending.code)
        XCTAssertEqual(phone.identityKey.x963Representation,
                       try XCTUnwrap(run.mac.newlyPaired).identityKey.x963Representation)
    }

    func testConfirmationExpiresAfter60Seconds() throws {
        let run = try pairingRun()
        let clock = ManualClock()
        let pending = PendingPairing(phone: try XCTUnwrap(run.mac.newlyPaired),
                                     transcriptHash: run.mac.keys.transcriptHash, clock: clock)
        clock.time += PendingPairing.validity
        XCTAssertTrue(pending.isExpired)
        XCTAssertThrowsError(try pending.confirm(enteredCode: pending.code)) { XCTAssertEqual($0 as? PairingError, .expired) }
    }

    func testRejectedPairingCannotBeConfirmed() throws {
        let run = try pairingRun()
        let pending = PendingPairing(phone: try XCTUnwrap(run.mac.newlyPaired),
                                     transcriptHash: run.mac.keys.transcriptHash, clock: ManualClock())
        pending.reject()
        XCTAssertThrowsError(try pending.confirm(enteredCode: pending.code)) { XCTAssertEqual($0 as? PairingError, .alreadyUsed) }
    }

    func testConfirmationIsOneShot() throws {
        let run = try pairingRun()
        let pending = PendingPairing(phone: try XCTUnwrap(run.mac.newlyPaired),
                                     transcriptHash: run.mac.keys.transcriptHash, clock: ManualClock())
        _ = try pending.confirm(enteredCode: pending.code)
        XCTAssertThrowsError(try pending.confirm(enteredCode: pending.code)) { XCTAssertEqual($0 as? PairingError, .alreadyUsed) }
    }

    func testClockGoingBackwardsCountsAsExpired() throws {
        let run = try pairingRun()
        let clock = ManualClock()
        let pending = PendingPairing(phone: try XCTUnwrap(run.mac.newlyPaired),
                                     transcriptHash: run.mac.keys.transcriptHash, clock: clock)
        clock.time -= 1
        XCTAssertThrowsError(try pending.confirm(enteredCode: pending.code)) { XCTAssertEqual($0 as? PairingError, .expired) }
    }

    // MARK: - Code tapé sur le Mac

    private func makePending(_ clock: ManualClock = ManualClock()) throws -> (PendingPairing, SessionKeys) {
        let run = try pairingRun()
        let p = PendingPairing(phone: try XCTUnwrap(run.mac.newlyPaired),
                               transcriptHash: run.mac.keys.transcriptHash, clock: clock)
        return (p, run.phone)
    }

    func testCodeShownOnThePhoneIsAccepted() throws {
        let (pending, phoneKeys) = try makePending()
        let shownOnPhone = PairingCode.make(transcriptHash: phoneKeys.transcriptHash)
        XCTAssertNoThrow(try pending.confirm(enteredCode: shownOnPhone))
    }

    func testCodeIsAcceptedWithoutTheSpace() throws {
        let (pending, _) = try makePending()
        XCTAssertNoThrow(try pending.confirm(enteredCode: pending.code.replacingOccurrences(of: " ", with: "")))
    }

    func testWrongCodeIsRefused() throws {
        let (pending, _) = try makePending()
        let wrong = pending.code == "000 000" ? "111 111" : "000 000"
        XCTAssertThrowsError(try pending.confirm(enteredCode: wrong)) {
            XCTAssertEqual($0 as? PairingError, .codeMismatch)
        }
        // Une faute de frappe n'annule pas tout : le bon code passe encore.
        XCTAssertNoThrow(try pending.confirm(enteredCode: pending.code))
    }

    func testThreeWrongCodesCancelThePairing() throws {
        let (pending, _) = try makePending()
        let wrong = pending.code == "000 000" ? "111 111" : "000 000"
        for _ in 0..<PendingPairing.maxAttempts {
            XCTAssertThrowsError(try pending.confirm(enteredCode: wrong))
        }
        XCTAssertTrue(pending.isCancelled)
        XCTAssertThrowsError(try pending.confirm(enteredCode: pending.code)) {
            XCTAssertEqual($0 as? PairingError, .alreadyUsed)
        }
    }

    func testCodeFromAnotherPairingIsRefused() throws {
        // Le tiers qui a vu le QR a son propre handshake : le code de l'iPhone légitime ne lui sert pas,
        // et inversement le code affiché sur son iPhone ne vaut pas pour l'appairage en attente du vrai.
        let (pending, _) = try makePending()
        let other = try pairingRun()
        let otherCode = PairingCode.make(transcriptHash: other.phone.transcriptHash)
        guard otherCode != pending.code else { return } // collision : 1 chance sur un million
        XCTAssertThrowsError(try pending.confirm(enteredCode: otherCode)) {
            XCTAssertEqual($0 as? PairingError, .codeMismatch)
        }
    }

    func testGarbageIsRefused() throws {
        // Un appairage neuf par saisie : au 3e essai faux, l'appairage est annulé.
        for entry in ["", "12345", "1234567", "abc def"] {
            let (pending, _) = try makePending()
            XCTAssertThrowsError(try pending.confirm(enteredCode: entry)) {
                XCTAssertEqual($0 as? PairingError, .codeMismatch)
            }
        }
    }
}
