import XCTest
import CoreGraphics
import CBeyondBridgeMacVDD

final class VirtualDisplayModeVerificationTests: XCTestCase {
    private func snapshot(logicalW: UInt = 1256, logicalH: UInt = 1416,
                          pixelW: UInt = 2512, pixelH: UInt = 2832,
                          boundsW: Double = 1256, boundsH: Double = 1416) -> BeyondBridgeMacVDDModeSnapshot {
        BeyondBridgeMacVDDModeSnapshot(displayID: 53,
            boundsPts: CGRect(x: 0, y: 0, width: boundsW, height: boundsH),
            logicalWidth: logicalW, logicalHeight: logicalH,
            pixelWidth: pixelW, pixelHeight: pixelH, refreshRate: 60)
    }

    func testReported175PercentModeWithDoubledDesktopBoundsIsNotSuccess() {
        // Matches the 18:58:46 report: requested logical size is correct but
        // the real desktop still uses the backing-pixel size in point space.
        XCTAssertFalse(snapshot(boundsW: 2512, boundsH: 2832).matches(
            logicalWidth: 1256, height: 1416, hiDPI: true))
    }

    func testSettled175PercentModeAcceptsDoubleBackingPixels() {
        XCTAssertTrue(snapshot().matches(logicalWidth: 1256, height: 1416, hiDPI: true))
    }

    func testDefaultModeRequiresMatchingLogicalBoundsAndBackingPixels() {
        let normal = snapshot(logicalW: 2200, logicalH: 2480,
                              pixelW: 2200, pixelH: 2480, boundsW: 2200, boundsH: 2480)
        XCTAssertTrue(normal.matches(logicalWidth: 2200, height: 2480, hiDPI: false))
        XCTAssertFalse(normal.matches(logicalWidth: 1256, height: 1416, hiDPI: true))
    }

    func testWrongBackingOrLogicalModeIsRejectedEvenWithMatchingBounds() {
        XCTAssertFalse(snapshot(pixelW: 1256, pixelH: 1416).matches(
            logicalWidth: 1256, height: 1416, hiDPI: true))
        XCTAssertFalse(snapshot(logicalW: 2512, logicalH: 2832).matches(
            logicalWidth: 1256, height: 1416, hiDPI: true))
    }
}
