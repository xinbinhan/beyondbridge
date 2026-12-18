public enum RemoteDesktopRetentionPolicy {
    public static func keepDisplayDuringUnlock(aqua: Bool, locked: Bool, displayID: UInt32, extended: Bool) -> Bool {
        aqua && locked && displayID != 0 && !extended
    }

    public static func preserve(stopping: Bool, extended: Bool, aqua: Bool, displayID: UInt32,
                                localMonitor: Bool, captureUncertain: Bool, localTakeover: Bool) -> Bool {
        !stopping && !extended && aqua && displayID != 0 && localMonitor && !captureUncertain && !localTakeover
    }
}
