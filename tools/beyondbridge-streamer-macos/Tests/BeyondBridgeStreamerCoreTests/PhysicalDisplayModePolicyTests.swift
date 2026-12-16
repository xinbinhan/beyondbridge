import XCTest
@testable import BeyondBridgeStreamerCore

final class PhysicalDisplayModePolicyTests: XCTestCase {
    private func mode(_ id: Int32, _ w: Int, _ h: Int, backing: Int = 2, hz: Double = 60) -> PhysicalDisplayMode {
        PhysicalDisplayMode(id: id, width: w, height: h, pixelWidth: w * backing, pixelHeight: h * backing, refreshRate: hz)
    }

    func testResolutionAnd150PercentChangeLogicalDesktopInsteadOfMagnifyingPixels() {
        let original = mode(1, 1800, 1169)
        let modes = [original, mode(2, 1920, 1080), mode(3, 1280, 720), mode(4, 960, 540)]
        XCTAssertEqual(PhysicalDisplayModePolicy.select(modes: modes, requestedWidth: 1920,
            requestedHeight: 1080, scalePercent: 100, original: original)?.id, 2)
        XCTAssertEqual(PhysicalDisplayModePolicy.select(modes: modes, requestedWidth: 1920,
            requestedHeight: 1080, scalePercent: 150, original: original)?.id, 3)
        XCTAssertEqual(PhysicalDisplayModePolicy.select(modes: modes, requestedWidth: 1920,
            requestedHeight: 1080, scalePercent: 200, original: original)?.id, 4)
    }

    func testExternalScreenUsesItsOwnSupportedModes() {
        let original = mode(10, 2560, 1440, backing: 1)
        let modes = [original, mode(11, 1280, 720, backing: 1), mode(12, 1600, 900, backing: 1)]
        XCTAssertEqual(PhysicalDisplayModePolicy.select(modes: modes, requestedWidth: 1920,
            requestedHeight: 1080, scalePercent: 150, original: original)?.id, 11)
    }

    func testNearestSupportedLogicalModeIsUsedWithoutInventingUnsupportedResolution() {
        let original = mode(1, 1800, 1169)
        let modes = [original, mode(2, 1280, 800), mode(3, 1920, 1200)]
        let result = PhysicalDisplayModePolicy.select(modes: modes, requestedWidth: 1920,
            requestedHeight: 1080, scalePercent: 150, original: original)
        XCTAssertEqual(result?.id, 2)
        XCTAssertTrue(modes.contains(result!))
    }

    func testPreferSharpHiDPIAndPreserveRefreshWhenLogicalDimensionsMatch() {
        let original = mode(1, 1920, 1080, hz: 120)
        let modes = [mode(2, 1280, 720, backing: 1, hz: 120), mode(3, 1280, 720), mode(4, 1280, 720, hz: 120)]
        XCTAssertEqual(PhysicalDisplayModePolicy.select(modes: modes, requestedWidth: 1920,
            requestedHeight: 1080, scalePercent: 150, original: original)?.id, 4)
    }

    func testAutoRestoresOriginalRetinaModeInsteadOfSelectingTinyNativePixelDesktop() {
        let original = mode(1, 1800, 1169)
        XCTAssertEqual(PhysicalDisplayModePolicy.select(modes: [mode(2, 3600, 2338, backing: 1), original],
            requestedWidth: 0, requestedHeight: 0, scalePercent: 0, original: original), original)
        XCTAssertNil(PhysicalDisplayModePolicy.select(modes: [], requestedWidth: 1920,
            requestedHeight: 1080, scalePercent: 150, original: original))
    }

    func testDuplicateTimingIDsDoNotConfuseHiDPIWithLowResolutionMode() {
        let sharp = mode(2, 1280, 720, backing: 2)
        let low = mode(2, 1280, 720, backing: 1)
        XCTAssertEqual(PhysicalDisplayModePolicy.select(modes: [low, sharp], requestedWidth: 1920,
            requestedHeight: 1080, scalePercent: 150, original: mode(1, 1920, 1080)), sharp)
    }

    func testScaleOnlyConfigChangeReinitializesPhysicalCaptureWithoutLosingPrivacy() {
        for privacy in [false, true] {
            var cfg = StreamSessionConfig()
            var payload = Data()
            writeUInt16BE(1920, into: &payload); writeUInt16BE(1080, into: &payload)
            payload.append(contentsOf: [60, 15, privacy ? ConfigFlags.virtualDisplay | ConfigFlags.privacyScreen : 0])
            writeUInt16BE(100, into: &payload); payload.append(0)
            _ = cfg.applyVideoConfigPayload(payload)
            payload[7] = 0; payload[8] = 150
            XCTAssertTrue(cfg.applyVideoConfigPayload(payload).reinitVideo)
            XCTAssertEqual(cfg.privacyScreen, privacy)
            XCTAssertEqual(cfg.streamScalePercent, 150)
        }
    }
}
