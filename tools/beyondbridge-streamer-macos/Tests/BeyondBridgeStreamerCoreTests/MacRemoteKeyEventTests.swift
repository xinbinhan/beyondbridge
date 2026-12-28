#if canImport(CoreGraphics)
import CoreGraphics
import XCTest
@testable import BeyondBridgeStreamerCore

final class MacRemoteKeyEventTests: XCTestCase {
    func testDeviceBitsForEveryLeftAndRightModifier() throws {
        let cases: [(UInt16, UInt64)] = [
            (0x3B, 0x40001), (0x3E, 0x42000),
            (0x38, 0x20002), (0x3C, 0x20004),
            (0x37, 0x100008), (0x36, 0x100010),
            (0x3A, 0x80020), (0x3D, 0x80040),
        ]
        for (key, expected) in cases {
            XCTAssertEqual(try XCTUnwrap(MacRemoteKeyEvent.modifierFlags(keyCode: key)).rawValue, expected)
        }
        XCTAssertNil(MacRemoteKeyEvent.modifierFlags(keyCode: 0x08))
    }

    func testControlCopyCarriesDeviceBitUntilModifierReleased() throws {
        let held = MacRemoteKeyEvent.heldFlags(keyCodes: [0x3B], capsLock: false)
        for down in [true, false] {
            let letter = try XCTUnwrap(MacRemoteKeyEvent.make(keyCode: 0x08, isDown: down, flags: held))
            XCTAssertEqual(letter.flags.rawValue & 0x40001, 0x40001)
        }
        let released = MacRemoteKeyEvent.heldFlags(keyCodes: [], capsLock: false)
        let up = try XCTUnwrap(MacRemoteKeyEvent.make(keyCode: 0x3B, isDown: false, flags: released))
        XCTAssertEqual(up.flags.rawValue & 0x42001, 0)
    }

    func testReleasingLeftControlKeepsRightControlAndCapsLock() {
        let both = MacRemoteKeyEvent.heldFlags(keyCodes: [0x3B, 0x3E], capsLock: true)
        XCTAssertEqual(both.rawValue & 0x52001, 0x52001)
        let right = MacRemoteKeyEvent.heldFlags(keyCodes: [0x3E], capsLock: true)
        XCTAssertEqual(right.rawValue & 0x52001, 0x52000)
        XCTAssertEqual(MacRemoteKeyEvent.heldFlags(keyCodes: [], capsLock: true), .maskAlphaShift)
    }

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
