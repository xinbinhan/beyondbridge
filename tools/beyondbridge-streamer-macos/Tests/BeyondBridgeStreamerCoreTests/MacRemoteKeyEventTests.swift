#if canImport(CoreGraphics)
import CoreGraphics
import XCTest
@testable import BeyondBridgeStreamerCore

final class MacRemoteKeyEventTests: XCTestCase {
    func testControlAndCommandCopySequencesUseNativeTransitions() throws {
        let modifiers: [(UInt16, CGEventFlags)] = [(0x3B, .maskControl), (0x37, .maskCommand)]
        for (modifier, flag) in modifiers {
            let events = try [
                XCTUnwrap(MacRemoteKeyEvent.make(keyCode: modifier, isDown: true, flags: flag)),
                XCTUnwrap(MacRemoteKeyEvent.make(keyCode: 0x08, isDown: true, flags: flag)),
                XCTUnwrap(MacRemoteKeyEvent.make(keyCode: 0x08, isDown: false, flags: flag)),
                XCTUnwrap(MacRemoteKeyEvent.make(keyCode: modifier, isDown: false, flags: [])),
            ]
            XCTAssertEqual(events.map(\.type), [.flagsChanged, .keyDown, .keyUp, .flagsChanged])
            XCTAssertTrue(events[1].flags.contains(flag))
            XCTAssertTrue(events[2].flags.contains(flag))
            XCTAssertFalse(events[3].flags.contains(flag))
            XCTAssertTrue(events.allSatisfy {
                $0.getIntegerValueField(.eventSourceStateID) == Int64(CGEventSourceStateID.hidSystemState.rawValue)
            })
        }
    }

    func testRightModifiersAndRemainingHeldFlags() throws {
        let keys: [UInt16] = [0x38, 0x3C, 0x3B, 0x3E, 0x3A, 0x3D, 0x37, 0x36]
        for key in keys {
            let event = try XCTUnwrap(MacRemoteKeyEvent.make(keyCode: key, isDown: false, flags: [.maskShift]))
            XCTAssertEqual(event.type, .flagsChanged)
            XCTAssertEqual(event.getIntegerValueField(.keyboardEventKeycode), Int64(key))
            XCTAssertTrue(event.flags.contains(.maskShift))
        }
    }

    func testCapsLockRetainsExistingKeyEventBehavior() throws {
        let event = try XCTUnwrap(MacRemoteKeyEvent.make(keyCode: 0x39, isDown: true, flags: [.maskAlphaShift]))
        let baseline = try XCTUnwrap(CGEvent(keyboardEventSource: nil, virtualKey: 0x39, keyDown: true))
        XCTAssertEqual(event.type, baseline.type)
    }
}
#endif
