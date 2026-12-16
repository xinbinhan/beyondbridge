import XCTest
@testable import BeyondBridgeStreamerCore

final class PhysicalDisplayTests: XCTestCase {
    func testBrandedAndLegacyVirtualDisplayNamesAreRecognized() {
        XCTAssertEqual(resolveActiveFloatingScreenIndices(displayNames: ["Built-in", "BB远控 虚拟显示器"]), [1])
        XCTAssertEqual(resolveActiveFloatingScreenIndices(displayNames: ["BEYONDBRIDGE 虚拟显示器", "External"]), [0])
    }

    func testCyclesMainAndExternalDisplaysInStableOrder() {
        let ids: [UInt32] = [42, 7, 21, 7, 0]
        XCTAssertEqual(DisplayMath.resolvePhysicalDisplay(displayIDs: ids, currentID: nil, mainID: 21, advance: false), 21)
        XCTAssertEqual(DisplayMath.resolvePhysicalDisplay(displayIDs: ids, currentID: 21, mainID: 21, advance: true), 7)
        XCTAssertEqual(DisplayMath.resolvePhysicalDisplay(displayIDs: Array(ids.reversed()), currentID: 7, mainID: 21, advance: true), 42)
        XCTAssertEqual(DisplayMath.resolvePhysicalDisplay(displayIDs: ids, currentID: 42, mainID: 21, advance: true), 21)
    }

    func testKeepsSelectionAcrossMediaReinitialization() {
        XCTAssertEqual(DisplayMath.resolvePhysicalDisplay(displayIDs: [1, 2], currentID: 2, mainID: 1, advance: false), 2)
    }

    func testUnpluggedOrVirtualSelectionFallsBackToMain() {
        XCTAssertEqual(DisplayMath.resolvePhysicalDisplay(displayIDs: [1, 2], currentID: 999, mainID: 1, advance: true), 1)
        XCTAssertEqual(DisplayMath.resolvePhysicalDisplay(displayIDs: [2], currentID: 1, mainID: 1, advance: false), 2)
        XCTAssertNil(DisplayMath.resolvePhysicalDisplay(displayIDs: [], currentID: 1, mainID: 1, advance: true))
    }

    func testSingleScreenIsANoop() {
        XCTAssertEqual(DisplayMath.resolvePhysicalDisplay(displayIDs: [3], currentID: 3, mainID: 3, advance: true), 3)
    }
}
