#if canImport(CoreGraphics)
import CoreGraphics

/// Native modifier transitions are flagsChanged, not ordinary keyDown/keyUp.
/// RDP clients track these transitions separately from a letter event's flags.
public enum MacRemoteKeyEvent {
    public static func make(keyCode: UInt16, isDown: Bool, flags: CGEventFlags) -> CGEvent? {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: isDown) else { return nil }
        switch keyCode {
        case 0x38, 0x3C, 0x3B, 0x3E, 0x3A, 0x3D, 0x37, 0x36:
            event.type = .flagsChanged
        default:
            break
        }
        event.flags = flags
        return event
    }
}
#endif
