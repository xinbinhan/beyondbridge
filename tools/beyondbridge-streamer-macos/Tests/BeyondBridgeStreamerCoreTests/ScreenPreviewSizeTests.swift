import XCTest
@testable import BeyondBridgeStreamerCore
final class ScreenPreviewSizeTests: XCTestCase {
    func testCapturedFramesRemainSmallAndKeepAspect() throws {
        for (width, height) in [(1172, 2748), (2480, 2200), (3600, 2338), (16, 9)] {
            let size = try XCTUnwrap(ScreenPreviewSize.resolve(width: width, height: height))
            XCTAssertLessThanOrEqual(max(size.width, size.height), 320)
            XCTAssertGreaterThan(size.width, 0)
            XCTAssertGreaterThan(size.height, 0)
            XCTAssertEqual(Double(size.width) / Double(size.height), Double(width) / Double(height), accuracy: 0.02)
        }
        XCTAssertNil(ScreenPreviewSize.resolve(width: 0, height: 1))
        XCTAssertNil(ScreenPreviewSize.resolve(width: 100, height: -1))
    }
}
