#if canImport(CoreGraphics)
import CoreGraphics

/// Native modifier transitions are flagsChanged, not ordinary keyDown/keyUp.
/// RDP clients track these transitions separately from a letter event's flags.
public enum MacRemoteKeyEvent {
    /// Generic flags alone lose the left/right state used by some RDP clients.
    /// Device bits are defined by IOKit's public IOLLEvent.h (NX_DEVICE*KEYMASK).
    public static func modifierFlags(keyCode: UInt16) -> CGEventFlags? {
        let generic: CGEventFlags
        let device: UInt64
        switch keyCode {
        case 0x3B: generic = .maskControl; device = 0x0001
        case 0x3E: generic = .maskControl; device = 0x2000
        case 0x38: generic = .maskShift; device = 0x0002
        case 0x3C: generic = .maskShift; device = 0x0004
        case 0x37: generic = .maskCommand; device = 0x0008
        case 0x36: generic = .maskCommand; device = 0x0010
        case 0x3A: generic = .maskAlternate; device = 0x0020
        case 0x3D: generic = .maskAlternate; device = 0x0040
        case 0x39: return .maskAlphaShift
        default: return nil
        }
        return CGEventFlags(rawValue: generic.rawValue | device)
    }

    public static func heldFlags(keyCodes: Set<UInt16>, capsLock: Bool) -> CGEventFlags {
        var flags: CGEventFlags = capsLock ? [.maskAlphaShift] : []
        for key in keyCodes {
            if let modifier = modifierFlags(keyCode: key) { flags.formUnion(modifier) }
        }
        return flags
    }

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
