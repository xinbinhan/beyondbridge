import Foundation

/// Committed IME text is already composed on the controlling device. Windows
/// App must forward its Unicode characters instead of interpreting virtual keys.
public enum NestedRdpTextPolicy {
    public static func needsUnicodeKeyboardMode(bundleIdentifier: String?, text: String) -> Bool {
        guard bundleIdentifier?.lowercased() == "com.microsoft.rdc.macos" else { return false }
        return text.unicodeScalars.contains { !CharacterSet.controlCharacters.contains($0) }
    }
}
