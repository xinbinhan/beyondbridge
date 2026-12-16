import Foundation

public enum MacScreenCycleStep: Equatable {
    case spaces([Int])
    case display(UInt32)
}

public enum MacScreenCyclePolicy {
    public static func next(displayIDs: [UInt32], currentDisplay: UInt32, mainDisplay: UInt32,
                            spaceIDs: [UInt64], currentSpace: UInt64) -> MacScreenCycleStep {
        if let index = spaceIDs.firstIndex(of: currentSpace), index + 1 < spaceIDs.count {
            return .spaces([1])
        }
        if let next = DisplayMath.resolvePhysicalDisplay(displayIDs: displayIDs, currentID: currentDisplay,
                                                         mainID: mainDisplay, advance: true), next != currentDisplay {
            return .display(next)
        }
        return .spaces(firstSteps(spaceIDs: spaceIDs, currentSpace: currentSpace))
    }

    public static func firstSteps(spaceIDs: [UInt64], currentSpace: UInt64) -> [Int] {
        guard let index = spaceIDs.firstIndex(of: currentSpace) else { return [] }
        return Array(repeating: -1, count: index)
    }

    // A dedicated workspace can match arbitrary client aspect ratios. SessionRunner
    // keeps warm lock screens physical and applies recovery policy to cold login.
    public static func wantsVirtualCapture(useVirtual: Bool, privacy: Bool, extend: Bool, hasPhysical: Bool) -> Bool {
        true
    }
}
