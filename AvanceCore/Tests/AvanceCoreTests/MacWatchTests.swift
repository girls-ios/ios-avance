import XCTest
@testable import AvanceCore

/// Red team J3, issue #13 [D3] : l'iPhone ne doit jamais dire « verrouillé » quand
/// l'agent Mac a simplement disparu.
final class MacWatchTests: XCTestCase {
    // #13 : agent tué pendant que tout allait bien → alerte, pas « verrouillé ».
    func testLinkLostWithoutDoubtIsUnreachableAndAlerts() {
        var watch = MacWatch()
        watch.announced(.unlocked, now: 0)
        XCTAssertTrue(watch.linkLost(now: 5))
        XCTAssertEqual(watch.protection, .unreachable(since: 5))
    }

    func testLinkLostBeforeAnyAnnouncementAlerts() {
        var watch = MacWatch()
        XCTAssertTrue(watch.linkLost(now: 1))
        XCTAssertEqual(watch.protection, .unreachable(since: 1))
    }

    // Départ normal : le Mac a annoncé la Doute avant la coupure.
    func testLinkLostAfterDoubtExpectsLockWithoutAlert() {
        var watch = MacWatch()
        watch.announced(.unlocked, now: 0)
        watch.announced(.doubt, now: 10)
        XCTAssertFalse(watch.linkLost(now: 12))
        XCTAssertEqual(watch.protection, .lockExpected(since: 12))
    }

    func testDoubtThenBackToUnlockedThenLinkLostAlerts() {
        var watch = MacWatch()
        watch.announced(.doubt, now: 10)
        watch.announced(.unlocked, now: 14) // iPhone revenu, Mac de nouveau en Présent
        XCTAssertTrue(watch.linkLost(now: 20))
    }

    func testLockedAnnouncementIsKeptAcrossLinkLoss() {
        var watch = MacWatch()
        watch.announced(.locked, now: 3)
        XCTAssertFalse(watch.linkLost(now: 8))
        XCTAssertEqual(watch.protection, .locked(since: 3))
    }

    func testOnlyOneAlertPerLoss() {
        var watch = MacWatch()
        XCTAssertTrue(watch.linkLost(now: 1))
        XCTAssertFalse(watch.linkLost(now: 2))
    }

    func testLockedStaysUntilMacSaysUnlocked() {
        var watch = MacWatch()
        watch.announced(.locked, now: 3)
        watch.linkRestored()
        XCTAssertEqual(watch.protection, .locked(since: 3))
        watch.announced(.locked, now: 9)
        XCTAssertEqual(watch.protection, .locked(since: 3))
        watch.announced(.unlocked, now: 10)
        XCTAssertEqual(watch.protection, .connected)
    }

    func testRestoreClearsUnreachableAndForgetsOldAnnouncement() {
        var watch = MacWatch()
        watch.announced(.doubt, now: 1)
        _ = watch.linkLost(now: 2)
        watch.linkRestored()
        XCTAssertEqual(watch.protection, .connected)
        XCTAssertNil(watch.lastAnnounced)
        // Nouvelle session sans annonce, puis coupure : alerte.
        XCTAssertTrue(watch.linkLost(now: 30))
    }

    func testResetForgetsEverything() {
        var watch = MacWatch()
        watch.announced(.locked, now: 1)
        watch.reset()
        XCTAssertEqual(watch.protection, .connected)
        XCTAssertNil(watch.lastAnnounced)
    }
}
