import XCTest
@testable import BeyondBridgeStreamerCore
final class RemoteDesktopRetentionPolicyTests: XCTestCase {
    func testLockedAquaReconnectKeepsExistingDesktopWhilePhysicalScreenIsCaptured() {
        XCTAssertTrue(RemoteDesktopRetentionPolicy.keepDisplayDuringUnlock(aqua: true, locked: true, displayID: 42, extended: false))
        XCTAssertFalse(RemoteDesktopRetentionPolicy.keepDisplayDuringUnlock(aqua: false, locked: true, displayID: 42, extended: false))
        XCTAssertFalse(RemoteDesktopRetentionPolicy.keepDisplayDuringUnlock(aqua: true, locked: false, displayID: 42, extended: false))
        XCTAssertFalse(RemoteDesktopRetentionPolicy.keepDisplayDuringUnlock(aqua: true, locked: true, displayID: 0, extended: false))
        XCTAssertFalse(RemoteDesktopRetentionPolicy.keepDisplayDuringUnlock(aqua: true, locked: true, displayID: 42, extended: true))
    }

    func testRetentionHasNoNetworkTimeoutAndEndsAtLocalTakeover() {
        XCTAssertTrue(RemoteDesktopRetentionPolicy.preserve(stopping: false, extended: false, aqua: true,
            displayID: 42, localMonitor: true, captureUncertain: false, localTakeover: false))
        for reason in 0..<7 {
            XCTAssertFalse(RemoteDesktopRetentionPolicy.preserve(stopping: reason == 0,
                extended: reason == 1, aqua: reason != 2, displayID: reason == 3 ? 0 : 42,
                localMonitor: reason != 4, captureUncertain: reason == 5, localTakeover: reason == 6))
        }
    }
}
