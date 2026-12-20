import XCTest
@testable import BeyondBridgeStreamerCore

final class PreloginDisplaySelectionTests: XCTestCase {
    func testColdLoginCanAdaptButWarmLockRetainsPhysicalScreen() {
        let state = PreloginDisplaySelection.adaptive
        XCTAssertFalse(state.deferVirtual(loginWindow: true, locked: true, hasPhysical: true))
        XCTAssertTrue(state.deferVirtual(loginWindow: false, locked: true, hasPhysical: true))
        XCTAssertFalse(state.deferVirtual(loginWindow: false, locked: false, hasPhysical: true))
        XCTAssertTrue(state.deferVirtual(loginWindow: true, locked: true, hasPhysical: true, extendDisplay: true))
    }
    func testLegacyLoginWindowUsesPhysicalScreenWithoutChangingModernAdaptivePolicy() {
        let state = PreloginDisplaySelection.adaptive
        XCTAssertTrue(state.deferVirtual(loginWindow: true, locked: true, hasPhysical: true, legacyLoginWindow: true))
        XCTAssertFalse(state.deferVirtual(loginWindow: true, locked: true, hasPhysical: false, legacyLoginWindow: true))
        XCTAssertFalse(state.deferVirtual(loginWindow: true, locked: false, hasPhysical: true, legacyLoginWindow: true))
        XCTAssertFalse(state.deferVirtual(loginWindow: true, locked: true, hasPhysical: true))
    }
    func testFailureFallsBackOnlyOnceUntilExplicitUserRetry() {
        var state = PreloginDisplaySelection.adaptive
        XCTAssertTrue(state.recoverToPhysical(hasPhysical: true))
        XCTAssertTrue(state.deferVirtual(loginWindow: true, locked: true, hasPhysical: true))
        XCTAssertFalse(state.recoverToPhysical(hasPhysical: true))
        state.toggle()
        XCTAssertFalse(state.deferVirtual(loginWindow: true, locked: true, hasPhysical: true))
    }
    func testHeadlessCannotFallBackToNonexistentScreen() {
        var state = PreloginDisplaySelection.adaptive
        XCTAssertFalse(state.recoverToPhysical(hasPhysical: false))
        XCTAssertFalse(state.deferVirtual(loginWindow: true, locked: true, hasPhysical: false))
    }
}
