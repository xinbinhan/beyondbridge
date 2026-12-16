#if canImport(CoreGraphics)
import CoreGraphics

/// Mission Control ignores some session/private-source arrow events. Use the
/// hardware-state source, real modifier transitions, and hardware arrow flags.
public enum MacSpaceShortcut {
    public static func events(direction: Int) -> [CGEvent]? {
        guard direction == -1 || direction == 1,
              let source = CGEventSource(stateID: .hidSystemState),
              let controlDown = CGEvent(keyboardEventSource: source, virtualKey: 59, keyDown: true),
              let arrowDown = CGEvent(keyboardEventSource: source, virtualKey: direction > 0 ? 124 : 123, keyDown: true),
              let arrowUp = CGEvent(keyboardEventSource: source, virtualKey: direction > 0 ? 124 : 123, keyDown: false),
              let controlUp = CGEvent(keyboardEventSource: source, virtualKey: 59, keyDown: false) else { return nil }
        controlDown.type = .flagsChanged
        controlDown.flags = .maskControl
        let arrowFlags: CGEventFlags = [.maskControl, .maskSecondaryFn, .maskNumericPad]
        arrowDown.flags = arrowFlags
        arrowUp.flags = arrowFlags
        controlUp.type = .flagsChanged
        controlUp.flags = []
        return [controlDown, arrowDown, arrowUp, controlUp]
    }
}
#endif
