import Foundation

public enum NestedRdpDisplayPolicy {
    public static func needsRefresh(previous: VirtualDisplaySpec?, next: VirtualDisplaySpec,
                                    newlyCreated: Bool, extendDisplay: Bool, manageWindows: Bool) -> Bool {
        guard let previous, !newlyCreated, !extendDisplay, manageWindows else { return false }
        return previous.logicalWidth != next.logicalWidth || previous.logicalHeight != next.logicalHeight
            || previous.hiDPI != next.hiDPI || previous.streamWidth != next.streamWidth
            || previous.streamHeight != next.streamHeight
    }

    public static func isNestedRdpClient(_ bundleIdentifier: String?) -> Bool {
        bundleIdentifier?.lowercased() == "com.microsoft.rdc.macos"
    }
}
