import XCTest
@testable import BeyondBridgeStreamerCore

final class NestedRdpDisplayPolicyTests: XCTestCase {
    private func spec(_ width: Int, _ height: Int, fps: Int = 60) -> VirtualDisplaySpec {
        VirtualDisplaySpec(streamWidth: width, streamHeight: height, logicalWidth: width,
                           logicalHeight: height, hiDPI: false, fps: fps)
    }

    func testEveryFoldAndUnfoldRefreshesAnExistingManagedDesktop() {
        let inner = spec(2480, 2200), outer = spec(1172, 2748)
        for (old, new) in [(inner, outer), (outer, inner), (inner, outer)] {
            XCTAssertTrue(NestedRdpDisplayPolicy.needsRefresh(previous: old, next: new,
                newlyCreated: false, extendDisplay: false, manageWindows: true))
        }
    }

    func testInitialConnectionFpsChangesAndExtendedDisplaysDoNotRefreshWindows() {
        let original = spec(2480, 2200), outer = spec(1172, 2748)
        XCTAssertFalse(NestedRdpDisplayPolicy.needsRefresh(previous: nil, next: outer,
            newlyCreated: true, extendDisplay: false, manageWindows: true))
        XCTAssertFalse(NestedRdpDisplayPolicy.needsRefresh(previous: original, next: spec(2480, 2200, fps: 30),
            newlyCreated: false, extendDisplay: false, manageWindows: true))
        XCTAssertFalse(NestedRdpDisplayPolicy.needsRefresh(previous: original, next: outer,
            newlyCreated: false, extendDisplay: true, manageWindows: true))
        XCTAssertFalse(NestedRdpDisplayPolicy.needsRefresh(previous: original, next: outer,
            newlyCreated: false, extendDisplay: false, manageWindows: false))
        XCTAssertTrue(NestedRdpDisplayPolicy.isNestedRdpClient("com.microsoft.rdc.macos"))
        XCTAssertFalse(NestedRdpDisplayPolicy.isNestedRdpClient("com.apple.TextEdit"))
        XCTAssertFalse(NestedRdpDisplayPolicy.isNestedRdpClient(nil))
    }
}
