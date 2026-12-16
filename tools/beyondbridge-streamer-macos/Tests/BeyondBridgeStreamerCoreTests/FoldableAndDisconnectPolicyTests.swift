import XCTest
@testable import BeyondBridgeStreamerCore

final class FoldableAndDisconnectPolicyTests: XCTestCase {
    func testFoldablePortraitIsNotClampedByPhysicalCaptureProtocol() {
        for (w, h) in [(2480, 2200), (2200, 2480)] {
            for flags in [UInt8(0), ConfigFlags.virtualDisplay | ConfigFlags.privacyScreen] {
                var cfg = StreamSessionConfig()
                var payload = Data()
                writeUInt16BE(UInt16(w), into: &payload); writeUInt16BE(UInt16(h), into: &payload)
                payload.append(contentsOf: [60, 15, flags]); writeUInt16BE(150, into: &payload)
                XCTAssertTrue(cfg.applyVideoConfigPayload(payload).reinitVideo)
                XCTAssertEqual(cfg.requestedWidth, w)
                XCTAssertEqual(cfg.requestedHeight, h)
                let size = DisplayMath.resolveStreamDimensions(displayPixelW: w, displayPixelH: h,
                    requestedW: cfg.requestedWidth, requestedH: cfg.requestedHeight)
                XCTAssertEqual(size.width, w)
                XCTAssertEqual(size.height, h)
            }
        }
    }

    func testLoginWorkerAndServiceHandoffCannotAutomaticallyRelockNewAquaSession() {
        XCTAssertFalse(SessionDisconnectPolicy.shouldLock(explicitLock: false, lockOnDisconnect: true,
            extend: false, extendDisconnect: false, loginWindow: true, serviceStopping: false))
        XCTAssertFalse(SessionDisconnectPolicy.shouldLock(explicitLock: false, lockOnDisconnect: true,
            extend: false, extendDisconnect: false, loginWindow: false, serviceStopping: true))
        XCTAssertTrue(SessionDisconnectPolicy.shouldLock(explicitLock: false, lockOnDisconnect: true,
            extend: false, extendDisconnect: false, loginWindow: false, serviceStopping: false))
    }

    func testExplicitRemoteLockAndExtendedDisconnectKeepTheirMeaning() {
        XCTAssertTrue(SessionDisconnectPolicy.shouldLock(explicitLock: true, lockOnDisconnect: false,
            extend: false, extendDisconnect: false, loginWindow: false, serviceStopping: true))
        XCTAssertFalse(SessionDisconnectPolicy.shouldLock(explicitLock: true, lockOnDisconnect: true,
            extend: true, extendDisconnect: false, loginWindow: false, serviceStopping: false))
        XCTAssertFalse(SessionDisconnectPolicy.shouldLock(explicitLock: false, lockOnDisconnect: true,
            extend: false, extendDisconnect: true, loginWindow: false, serviceStopping: false))
    }
}
