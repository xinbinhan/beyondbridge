import XCTest
@testable import BeyondBridgeStreamerCore

final class PrivacyCleanupTests: XCTestCase {
    func testQueuedEnableCannotSurviveCloseOrOverrideNewerDisable() throws {
        let lifecycle = PrivacyCurtainLifecycle()
        let enable = try XCTUnwrap(lifecycle.request())
        let disable = try XCTUnwrap(lifecycle.request())
        XCTAssertFalse(lifecycle.isCurrent(enable))
        XCTAssertTrue(lifecycle.isCurrent(disable))
        lifecycle.invalidate()
        XCTAssertFalse(lifecycle.isCurrent(disable))
        let reconfigured = try XCTUnwrap(lifecycle.request())
        XCTAssertTrue(lifecycle.isCurrent(reconfigured))
        lifecycle.invalidate(permanently: true)
        XCTAssertFalse(lifecycle.isCurrent(reconfigured))
        XCTAssertNil(lifecycle.request())
        lifecycle.invalidate()
        XCTAssertNil(lifecycle.request(), "temporary close must not reopen a finished session")
    }

    func testNormalDisplayBlendIsRestoredBeforeReservationRelease() {
        var calls: [String] = []
        let fade = PrivacyDisplayFade(acquire: { calls.append("acquire"); return 7 },
            fade: { token, from, to in calls.append("fade:\(token):\(Int(from))->\(Int(to))"); return true },
            release: { token in calls.append("release:\(token)"); return true })
        XCTAssertTrue(fade.begin())
        XCTAssertTrue(fade.begin())
        XCTAssertTrue(fade.restore())
        XCTAssertTrue(fade.restore())
        XCTAssertEqual(calls, ["acquire", "fade:7:0->1", "fade:7:1->0", "release:7"])
    }

    func testExpiredTokenGetsFreshReservationToRestoreNormalBlend() {
        var next: UInt32 = 0
        var restored: [UInt32] = []
        var released: [UInt32] = []
        let fade = PrivacyDisplayFade(acquire: { next += 1; return next },
            fade: { token, _, to in
                if to == 0 { restored.append(token); return token == 2 }
                return true
            }, release: { token in released.append(token); return token == 2 })
        XCTAssertTrue(fade.begin())
        XCTAssertTrue(fade.restore())
        XCTAssertEqual(restored, [1, 2])
        XCTAssertEqual(released, [1, 2])
    }

    func testFailedCleanupRemainsRetryableWithoutAcquiringOnUnrelatedSessions() {
        var available = true
        var releasesWork = false
        var acquisitions = 0
        let fade = PrivacyDisplayFade(acquire: { acquisitions += 1; return available ? UInt32(acquisitions) : nil },
            fade: { _, _, to in to == 1 || releasesWork }, release: { _ in releasesWork })
        XCTAssertTrue(fade.restore())
        XCTAssertEqual(acquisitions, 0)
        XCTAssertTrue(fade.begin())
        available = false
        XCTAssertFalse(fade.restore())
        available = true
        releasesWork = true
        XCTAssertTrue(fade.restore())
        let finishedAcquisitions = acquisitions
        XCTAssertTrue(fade.restore())
        XCTAssertEqual(acquisitions, finishedAcquisitions)
    }

    func testFailedBlackoutDoesNotReportAnEngagedPrivacyTransition() {
        let fade = PrivacyDisplayFade(acquire: { 4 }, fade: { _, _, _ in false }, release: { _ in true })
        XCTAssertFalse(fade.begin())
        XCTAssertFalse(fade.begin())
        XCTAssertTrue(fade.restore())
    }

    func testSuccessfulReleaseAlsoRestoresDisplayWhenExplicitUnfadeFails() {
        var acquisitions = 0
        let fade = PrivacyDisplayFade(acquire: { acquisitions += 1; return 1 },
            fade: { _, _, to in to == 1 }, release: { _ in true })
        XCTAssertTrue(fade.begin())
        XCTAssertTrue(fade.restore())
        XCTAssertEqual(acquisitions, 1)
    }
}
