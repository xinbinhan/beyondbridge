import XCTest
@testable import BeyondBridgeStreamerCore

final class NestedRdpWindowStabilityTests: XCTestCase {
    func testFullscreenFlagAloneDoesNotFinishAnAnimatingWindow() {
        var state = NestedRdpWindowStability()
        func sample(_ width: Double, _ ms: UInt64) -> Bool {
            state.observe(x: 0, y: 0, width: width, height: 900, fullscreen: true,
                          expectedFullscreen: true, nowNs: ms * 1_000_000)
        }
        XCTAssertFalse(sample(1000, 0))
        XCTAssertFalse(sample(900, 80))
        XCTAssertFalse(sample(800, 160))
        XCTAssertFalse(sample(800, 240))
        XCTAssertTrue(sample(800, 280))
    }

    func testWrongStateInvalidBoundsAndClockResetRestartQuietPeriod() {
        var state = NestedRdpWindowStability()
        func sample(_ ms: UInt64, fullscreen: Bool = false, width: Double = 800) -> Bool {
            state.observe(x: 0, y: 0, width: width, height: 900, fullscreen: fullscreen,
                          expectedFullscreen: false, nowNs: ms * 1_000_000)
        }
        XCTAssertFalse(sample(100))
        XCTAssertFalse(sample(230, fullscreen: true))
        XCTAssertFalse(sample(240))
        XCTAssertFalse(sample(360, width: .nan))
        XCTAssertFalse(sample(400))
        XCTAssertFalse(sample(350))
        XCTAssertFalse(sample(460))
        XCTAssertTrue(sample(470))
    }

    func testWatchdogStartsAfterAdaptationAndIgnoresOldGenerations() {
        var recovery = VideoStartupRecovery()
        let old = recovery.begin(nowNs: 0)
        let current = recovery.begin(nowNs: 1_000_000_000)
        recovery.captureStarting(generation: current, nowNs: 4_000_000_000)
        recovery.captureStarting(generation: old, nowNs: 0)
        XCTAssertEqual(recovery.poll(nowNs: 4_100_000_000), .none)
        XCTAssertEqual(recovery.poll(nowNs: 7_000_000_000), .rebuild)
    }
}
