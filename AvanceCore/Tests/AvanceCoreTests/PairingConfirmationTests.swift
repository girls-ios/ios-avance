import CryptoKit
import XCTest
@testable import AvanceCore

/// Tests de la confirmation d'appairage (audit J4, constat C-01, issue #25).
/// Menace couverte : S4, un tiers qui voit le QR et répond avant l'iPhone légitime.
/// Le Mac n'enregistre l'iPhone qu'après confirmation d'un code affiché des deux côtés.
final class PairingConfirmationTests: XCTestCase {

    private typealias T = TestSupport

    /// Appairage complet : renvoie le résultat côté Mac et les clés côté iPhone.
    private func pairingRun(_ d: T.Devices = T.Devices()) throws -> (mac: MacHandshake.Result, phone: SessionKeys) {
        let offer = PairingOffer(macIdentityKey: d.mac.publicKey, clock: ManualClock())
        let payload = try PairingPayload(qrString: try XCTUnwrap(offer.qrString))
        let mac = MacHandshake(identity: d.mac, mode: .pairing(offer))
        let phone = PhoneHandshake(identity: d.phone, mode: .pairing(payload, biometricKey: d.bio.publicKey))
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
        let phone = try pending.confirm()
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
        XCTAssertThrowsError(try pending.confirm()) { XCTAssertEqual($0 as? PairingError, .expired) }
    }

    func testRejectedPairingCannotBeConfirmed() throws {
        let run = try pairingRun()
        let pending = PendingPairing(phone: try XCTUnwrap(run.mac.newlyPaired),
                                     transcriptHash: run.mac.keys.transcriptHash, clock: ManualClock())
        pending.reject()
        XCTAssertThrowsError(try pending.confirm()) { XCTAssertEqual($0 as? PairingError, .alreadyUsed) }
    }

    func testConfirmationIsOneShot() throws {
        let run = try pairingRun()
        let pending = PendingPairing(phone: try XCTUnwrap(run.mac.newlyPaired),
                                     transcriptHash: run.mac.keys.transcriptHash, clock: ManualClock())
        _ = try pending.confirm()
        XCTAssertThrowsError(try pending.confirm()) { XCTAssertEqual($0 as? PairingError, .alreadyUsed) }
    }

    func testClockGoingBackwardsCountsAsExpired() throws {
        let run = try pairingRun()
        let clock = ManualClock()
        let pending = PendingPairing(phone: try XCTUnwrap(run.mac.newlyPaired),
                                     transcriptHash: run.mac.keys.transcriptHash, clock: clock)
        clock.time -= 1
        XCTAssertThrowsError(try pending.confirm()) { XCTAssertEqual($0 as? PairingError, .expired) }
    }
}
