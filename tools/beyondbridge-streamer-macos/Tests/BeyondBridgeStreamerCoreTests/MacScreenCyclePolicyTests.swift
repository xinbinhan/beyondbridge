import XCTest
@testable import BeyondBridgeStreamerCore

final class MacScreenCyclePolicyTests: XCTestCase {
    func testVisitsSpacesBeforeMovingToExternalMonitor() {
        XCTAssertEqual(MacScreenCyclePolicy.next(displayIDs: [10, 20], currentDisplay: 10, mainDisplay: 10,
                                                 spaceIDs: [1, 2], currentSpace: 1), .spaces([1]))
        XCTAssertEqual(MacScreenCyclePolicy.next(displayIDs: [10, 20], currentDisplay: 10, mainDisplay: 10,
                                                 spaceIDs: [1, 2], currentSpace: 2), .display(20))
        XCTAssertEqual(MacScreenCyclePolicy.next(displayIDs: [10, 20], currentDisplay: 20, mainDisplay: 10,
                                                 spaceIDs: [8, 9, 11], currentSpace: 11), .display(10))
    }
    func testSingleSpaceMonitorStillAdvancesToOtherMonitor() {
        XCTAssertEqual(MacScreenCyclePolicy.next(displayIDs: [10, 20], currentDisplay: 10, mainDisplay: 10,
                                                 spaceIDs: [1], currentSpace: 1), .display(20))
    }
    func testSingleMonitorWrapsAndNewMonitorStartsAtFirstSpace() {
        XCTAssertEqual(MacScreenCyclePolicy.next(displayIDs: [10], currentDisplay: 10, mainDisplay: 10,
                                                 spaceIDs: [1, 2, 3], currentSpace: 3), .spaces([-1, -1]))
        XCTAssertEqual(MacScreenCyclePolicy.firstSteps(spaceIDs: [8, 9, 11], currentSpace: 11), [-1, -1])
    }
    func testPrivacyPreservesAdaptiveVirtualWorkspace() {
        XCTAssertTrue(MacScreenCyclePolicy.wantsVirtualCapture(useVirtual: true, privacy: true, extend: false, hasPhysical: true))
        XCTAssertTrue(MacScreenCyclePolicy.wantsVirtualCapture(useVirtual: true, privacy: false, extend: false, hasPhysical: true))
        XCTAssertTrue(MacScreenCyclePolicy.wantsVirtualCapture(useVirtual: true, privacy: true, extend: false, hasPhysical: false))
        XCTAssertTrue(MacScreenCyclePolicy.wantsVirtualCapture(useVirtual: true, privacy: true, extend: true, hasPhysical: true))
        XCTAssertTrue(MacScreenCyclePolicy.wantsVirtualCapture(useVirtual: false, privacy: false, extend: false, hasPhysical: true))
    }
}
