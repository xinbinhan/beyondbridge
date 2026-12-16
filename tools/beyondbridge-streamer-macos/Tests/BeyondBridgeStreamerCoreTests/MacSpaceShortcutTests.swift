#if canImport(CoreGraphics)
import CoreGraphics
import XCTest
@testable import BeyondBridgeStreamerCore

final class MacSpaceShortcutTests: XCTestCase {
    func testHardwareSourceModifierAndArrowSequence() throws {
        for direction in [-1, 1] {
            let events = try XCTUnwrap(MacSpaceShortcut.events(direction: direction))
            XCTAssertEqual(events.map(\.type), [.flagsChanged, .keyDown, .keyUp, .flagsChanged])
            XCTAssertEqual(events.map { $0.getIntegerValueField(.keyboardEventKeycode) },
                           [59, direction > 0 ? 124 : 123, direction > 0 ? 124 : 123, 59])
            XCTAssertTrue(events.allSatisfy { $0.getIntegerValueField(.eventSourceStateID) == Int64(CGEventSourceStateID.hidSystemState.rawValue) })
            XCTAssertTrue(events[1].flags.contains([.maskControl, .maskSecondaryFn, .maskNumericPad]))
            XCTAssertFalse(events[3].flags.contains(.maskControl))
        }
    }

    func testRejectsInvalidDirection() {
        XCTAssertNil(MacSpaceShortcut.events(direction: 0))
    }
}
#endif
