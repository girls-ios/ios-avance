import XCTest
@testable import AvanceCore

/// Red team J3 : issues #6 (D6, verrouillage abandonné) et #12 (E4, fausse notification).
final class LockGuardTests: XCTestCase {
    private let config = LockGuardConfig.default

    // [D6] #6 : tant que la session reste ouverte, l'agent relance le verrouillage sans fin.
    func testKeepsRelockingWhileSessionStaysUnlocked() {
        var guard_ = LockGuard()
        guard_.lockRequested(now: 0)
        var relocks = 0
        var t: TimeInterval = 0
        while t <= 120 {
            if guard_.observe(sessionLocked: false, now: t).contains(.relock) { relocks += 1 }
            t += 2 // un tick toutes les 2 s, comme l'agent
        }
        // Avant le correctif : 1 seule nouvelle tentative, puis plus rien.
        XCTAssertGreaterThanOrEqual(relocks, 25)
        guard case .enforcing = guard_.phase else { return XCTFail("le garde a abandonné") }
    }

    func testRelockSpacedByRetryInterval() {
        var guard_ = LockGuard()
        guard_.lockRequested(now: 0)
        XCTAssertFalse(guard_.observe(sessionLocked: false, now: 1).contains(.relock))
        XCTAssertTrue(guard_.observe(sessionLocked: false, now: config.retryInterval).contains(.relock))
        XCTAssertFalse(guard_.observe(sessionLocked: false, now: config.retryInterval + 1).contains(.relock))
    }

    func testAlertsExactlyOnce() {
        var guard_ = LockGuard()
        guard_.lockRequested(now: 0)
        var alerts = 0
        for t in stride(from: 0.0, through: 60, by: 2) {
            if guard_.observe(sessionLocked: false, now: t).contains(.alert) {
                alerts += 1
                XCTAssertGreaterThanOrEqual(t, config.alertAfter)
            }
        }
        XCTAssertEqual(alerts, 1)
    }

    func testStopsOnceSessionSeenLocked() {
        var guard_ = LockGuard()
        guard_.lockRequested(now: 0)
        XCTAssertEqual(guard_.observe(sessionLocked: true, now: 2), [])
        XCTAssertEqual(guard_.phase, .confirmed)
        XCTAssertEqual(guard_.observe(sessionLocked: true, now: 4), [])
    }

    // Filet : notification de déverrouillage perdue, le tick constate quand même le retour.
    func testTickDetectsRealUnlockAfterConfirmedLock() {
        var guard_ = LockGuard()
        guard_.lockRequested(now: 0)
        _ = guard_.observe(sessionLocked: true, now: 2)
        XCTAssertEqual(guard_.observe(sessionLocked: false, now: 10), .userUnlocked)
        XCTAssertEqual(guard_.phase, .idle)
        XCTAssertEqual(guard_.observe(sessionLocked: false, now: 12), [])
    }

    func testClockGoingBackwardsStillRelocks() {
        var guard_ = LockGuard()
        guard_.lockRequested(now: 100)
        XCTAssertTrue(guard_.observe(sessionLocked: false, now: 50).contains(.relock))
    }

    func testIdleDoesNothing() {
        var guard_ = LockGuard()
        XCTAssertEqual(guard_.observe(sessionLocked: false, now: 10), [])
        XCTAssertEqual(guard_.phase, .idle)
    }

    // [E4] #12 : « déverrouillée » alors que la session n'a jamais été vue verrouillée.
    func testRejectsUnlockBeforeLockWasSeen() {
        var guard_ = LockGuard()
        guard_.lockRequested(now: 0)
        XCTAssertFalse(guard_.acceptUserUnlock(sessionLocked: false))
        guard case .enforcing = guard_.phase else { return XCTFail("le garde a été désarmé") }
    }

    // [E4] #12 : « déverrouillée » alors que la session est en fait verrouillée.
    func testRejectsUnlockWhileSessionLocked() {
        var guard_ = LockGuard()
        guard_.lockRequested(now: 0)
        _ = guard_.observe(sessionLocked: true, now: 2)
        XCTAssertFalse(guard_.acceptUserUnlock(sessionLocked: true))
        XCTAssertEqual(guard_.phase, .confirmed)
    }

    func testAcceptsRealUnlockAfterConfirmedLock() {
        var guard_ = LockGuard()
        guard_.lockRequested(now: 0)
        _ = guard_.observe(sessionLocked: true, now: 2)
        XCTAssertTrue(guard_.acceptUserUnlock(sessionLocked: false))
        XCTAssertEqual(guard_.phase, .idle)
    }

    func testRepeatedLockRequestKeepsOriginalDeadline() {
        var guard_ = LockGuard()
        guard_.lockRequested(now: 0)
        guard_.lockRequested(now: 5)
        XCTAssertTrue(guard_.observe(sessionLocked: false, now: config.alertAfter).contains(.alert))
    }

    func testResetGoesIdle() {
        var guard_ = LockGuard()
        guard_.lockRequested(now: 0)
        guard_.reset()
        XCTAssertEqual(guard_.phase, .idle)
    }
}
