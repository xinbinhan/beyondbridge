import XCTest
@testable import BeyondBridgeStreamerCore

final class ScreenPickerSelectionTests: XCTestCase {
    func testDirectSelectionMovesToTargetWithoutWrappingAcrossOtherDisplays() {
        XCTAssertEqual(MacScreenCyclePolicy.selectionSteps(spaceIDs: [1, 40, 53], current: 1, target: 53), [1, 1])
        XCTAssertEqual(MacScreenCyclePolicy.selectionSteps(spaceIDs: [1, 40, 53], current: 53, target: 1), [-1, -1])
        XCTAssertEqual(MacScreenCyclePolicy.selectionSteps(spaceIDs: [1, 40], current: 40, target: 40), [])
    }
    func testRemovedOrAmbiguousSpacesAreRejected() {
        XCTAssertNil(MacScreenCyclePolicy.selectionSteps(spaceIDs: [1, 40], current: 1, target: 53))
        XCTAssertNil(MacScreenCyclePolicy.selectionSteps(spaceIDs: [1, 1], current: 1, target: 1))
        XCTAssertNil(MacScreenCyclePolicy.selectionSteps(spaceIDs: [1, 40], current: 99, target: 40))
    }
}
