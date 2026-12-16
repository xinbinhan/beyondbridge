import XCTest
@testable import BeyondBridgeStreamerCore

final class SpaceSwitchPolicyTests: XCTestCase {
    func testVisitsDesktopAndFullscreenSpacesInDockOrder() {
        XCTAssertEqual(SpaceSwitchPolicy.nextSteps(spaceIDs: [9, 42, 7], currentID: 9), [1])
        XCTAssertEqual(SpaceSwitchPolicy.nextSteps(spaceIDs: [9, 42, 7], currentID: 42), [1])
    }

    func testWrapsFromLastToFirstUsingNativeTransitions() {
        XCTAssertEqual(SpaceSwitchPolicy.nextSteps(spaceIDs: [9, 42, 7], currentID: 7), [-1, -1])
    }

    func testNoMovementForOneOrMissingSpace() {
        XCTAssertEqual(SpaceSwitchPolicy.nextSteps(spaceIDs: [9], currentID: 9), [])
        XCTAssertEqual(SpaceSwitchPolicy.nextSteps(spaceIDs: [], currentID: 9), [])
        XCTAssertEqual(SpaceSwitchPolicy.nextSteps(spaceIDs: [9, 42], currentID: 7), [])
    }
}
