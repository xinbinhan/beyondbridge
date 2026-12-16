import XCTest
@testable import BeyondBridgeStreamerCore

final class AutomaticUnlockTransitionTests: XCTestCase {
    func testFirstLoginNeverMasksManualPasswordInput() {
        var state = AutomaticUnlockTransition()
        state.begin(nowNs: 100, passwordBytes: 16, loginWindow: true)
        XCTAssertFalse(state.isPending)
        XCTAssertTrue(state.requiresManualInput)
        XCTAssertFalse(state.expire(nowNs: UInt64.max))
        XCTAssertFalse(state.finish(success: true))
        XCTAssertTrue(state.requiresManualInput)
    }

    func testTimeoutReleasesInputAndRejectsLateSuccess() {
        var state = AutomaticUnlockTransition()
        state.begin(nowNs: 1_000_000_000, passwordBytes: 16, loginWindow: false)
        XCTAssertTrue(state.isPending)
        XCTAssertFalse(state.expire(nowNs: 12_999_999_999))
        XCTAssertTrue(state.expire(nowNs: 13_000_000_000))
        XCTAssertFalse(state.isPending)
        XCTAssertTrue(state.requiresManualInput)
        XCTAssertFalse(state.finish(success: true))
        XCTAssertTrue(state.requiresManualInput)
    }

    func testNormalUnlockSuccessAndFailure() {
        var state = AutomaticUnlockTransition()
        state.begin(nowNs: 0, passwordBytes: 16, loginWindow: false)
        XCTAssertTrue(state.finish(success: true))
        XCTAssertFalse(state.requiresManualInput)
        XCTAssertFalse(state.expire(nowNs: UInt64.max))
        state.begin(nowNs: 0, passwordBytes: 16, loginWindow: false)
        XCTAssertTrue(state.finish(success: false))
        XCTAssertTrue(state.requiresManualInput)
    }

    func testLongPasswordReceivesEnoughTimeAndNoPasswordDoesNotWait() {
        var state = AutomaticUnlockTransition()
        state.begin(nowNs: 0, passwordBytes: 512, loginWindow: false)
        XCTAssertFalse(state.expire(nowNs: 36_999_999_999))
        XCTAssertTrue(state.expire(nowNs: 37_000_000_000))
        state.begin(nowNs: 0, passwordBytes: 0, loginWindow: false)
        XCTAssertFalse(state.isPending)
    }
}
