import Foundation

public enum SpaceSwitchPolicy {
    /// Native Mission Control navigation includes both desktop and full-screen spaces.
    /// At the right edge, walk back to the first space instead of getting stuck.
    public static func nextSteps(spaceIDs: [UInt64], currentID: UInt64) -> [Int] {
        guard spaceIDs.count > 1, let index = spaceIDs.firstIndex(of: currentID) else { return [] }
        return index + 1 < spaceIDs.count ? [1] : Array(repeating: -1, count: index)
    }
}
