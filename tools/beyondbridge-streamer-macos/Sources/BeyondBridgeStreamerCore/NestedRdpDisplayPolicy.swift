import Foundation

public enum NestedRdpDisplayPolicy {
    public static func portraitWindowSize(display: CGSize) -> CGSize? {
        guard display.width >= 160, display.height > display.width * 1.8 else { return nil }
        return CGSize(width: floor(display.width * 0.9), height: floor(display.height * 0.9))
    }

    public static func refreshAfterSpaceChange(moved: Bool, fullscreen: Bool, virtual: Bool,
                                               width: Int, height: Int) -> Bool {
        moved && fullscreen && virtual && width > 0 && Double(height) > Double(width) * 1.8
    }

    public static func enteringOuterScreen(previous: VirtualDisplaySpec?, next: VirtualDisplaySpec) -> Bool {
        guard let previous else { return false }
        return Double(previous.streamHeight) <= Double(previous.streamWidth) * 1.8
            && Double(next.streamHeight) > Double(next.streamWidth) * 1.8
    }

    public static func overlapsTarget(_ window: CGRect, _ display: CGRect) -> Bool {
        let overlap = window.intersection(display)
        guard !overlap.isEmpty else { return false }
        return overlap.width * overlap.height >= min(window.width * window.height, display.width * display.height) * 0.5
    }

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
