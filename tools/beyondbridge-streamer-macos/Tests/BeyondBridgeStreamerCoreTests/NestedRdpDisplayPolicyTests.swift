import XCTest
@testable import BeyondBridgeStreamerCore

final class NestedRdpDisplayPolicyTests: XCTestCase {
    func testOldInnerWindowStillMatchesNarrowOuterDisplay() {
        let inner = CGRect(x: 0, y: 0, width: 2480, height: 2200)
        let outer = CGRect(x: 0, y: 0, width: 1172, height: 2748)
        XCTAssertTrue(NestedRdpDisplayPolicy.overlapsTarget(inner, outer))
        XCTAssertFalse(NestedRdpDisplayPolicy.overlapsTarget(inner.offsetBy(dx: 1100, dy: 0), outer))
    }

    func testOnlyRefreshConfirmedOuterFullscreenDestination() {
        func refresh(_ moved: Bool, _ full: Bool, _ virtual: Bool, _ width: Int) -> Bool {
            NestedRdpDisplayPolicy.refreshAfterSpaceChange(moved: moved, fullscreen: full,
                virtual: virtual, width: width, height: 2748)
        }
        XCTAssertTrue(refresh(true, true, true, 1172))
        XCTAssertFalse(refresh(false, true, true, 1172))
        XCTAssertFalse(refresh(true, false, true, 1172))
        XCTAssertFalse(refresh(true, true, false, 1172))
        XCTAssertFalse(refresh(true, true, true, 2480))
    }

    func testPortraitIntermediateWindowFitsCurrentDisplay() throws {
        let display = CGSize(width: 670, height: 1570)
        let target = try XCTUnwrap(NestedRdpDisplayPolicy.portraitWindowSize(display: display))
        XCTAssertLessThan(target.width, display.width)
        XCTAssertLessThan(target.height, display.height)
        XCTAssertEqual(target.width / target.height, display.width / display.height, accuracy: 0.002)
        XCTAssertNil(NestedRdpDisplayPolicy.portraitWindowSize(display: CGSize(width: 2480, height: 2200)))
    }

    func testWindowsAppDesktopKeepsPhoneAspectWhenMinimumWidthIsApplied() {
        let requested = VirtualDisplayMath.resolveVirtualDisplaySpec(requestedW: 1172, requestedH: 2748,
            fps: 120, scalePercent: 200, extendDisplay: false)
        XCTAssertEqual(requested.logicalWidth, 586)
        let adjusted = NestedRdpDisplayPolicy.compatibleDesktop(requested, enabled: true)
        XCTAssertEqual(adjusted.logicalWidth, 640)
        XCTAssertEqual(adjusted.logicalHeight, 1500)
        XCTAssertEqual(adjusted.streamWidth, 1172)
        XCTAssertEqual(adjusted.streamHeight, 2748)
        XCTAssertEqual(Double(adjusted.logicalWidth) / Double(adjusted.logicalHeight),
            Double(adjusted.streamWidth) / Double(adjusted.streamHeight), accuracy: 0.001)
        XCTAssertEqual(NestedRdpDisplayPolicy.compatibleDesktop(requested, enabled: false), requested)
        let inner = VirtualDisplayMath.resolveVirtualDisplaySpec(requestedW: 2200, requestedH: 2480,
            fps: 120, scalePercent: 200, extendDisplay: false)
        XCTAssertEqual(NestedRdpDisplayPolicy.compatibleDesktop(inner, enabled: true), inner)
    }

    func testNativeResizeSkipsFullscreenCyclingOnlyForCompatibleWidth() {
        let outer = VirtualDisplayMath.resolveVirtualDisplaySpec(requestedW: 1172, requestedH: 2748,
            fps: 60, scalePercent: 200, extendDisplay: false)
        XCTAssertFalse(NestedRdpDisplayPolicy.usesNativeResize(outer, compatibility: true))
        let fixed = NestedRdpDisplayPolicy.compatibleDesktop(outer, enabled: true)
        XCTAssertTrue(NestedRdpDisplayPolicy.usesNativeResize(fixed, compatibility: true))
        XCTAssertFalse(NestedRdpDisplayPolicy.usesNativeResize(fixed, compatibility: false))
        XCTAssertFalse(NestedRdpDisplayPolicy.usesNativeResize(nil, compatibility: true))
    }

    private func spec(_ width: Int, _ height: Int, fps: Int = 60) -> VirtualDisplaySpec {
        VirtualDisplaySpec(streamWidth: width, streamHeight: height, logicalWidth: width,
                           logicalHeight: height, hiDPI: false, fps: fps)
    }

    func testEveryFoldAndUnfoldRefreshesAnExistingManagedDesktop() {
        let inner = spec(2480, 2200), outer = spec(1172, 2748)
        XCTAssertTrue(NestedRdpDisplayPolicy.enteringOuterScreen(previous: inner, next: outer))
        XCTAssertFalse(NestedRdpDisplayPolicy.enteringOuterScreen(previous: outer, next: inner))
        XCTAssertFalse(NestedRdpDisplayPolicy.enteringOuterScreen(previous: outer, next: outer))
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
