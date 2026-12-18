import Foundation

// One bounded recovery budget per requested configuration. All runtime access
// is protected by the owning session lock; late output from an old encoder
// must not mark a replacement encoder as ready.
public struct VideoStartupRecovery {
    public enum Action: Equatable { case none, rebuild, exhausted }
    private var generation: UInt64 = 0
    private var startedAtNs: UInt64?
    private var attempts = 0
    public init() {}

    public mutating func resetBudget() {
        attempts = 0
        startedAtNs = nil
    }

    public mutating func begin(nowNs: UInt64) -> UInt64 {
        generation &+= 1
        startedAtNs = nowNs
        return generation
    }

    public mutating func encodedFrame(generation: UInt64) {
        if generation == self.generation { startedAtNs = nil }
    }

    public mutating func captureStarting(generation: UInt64, nowNs: UInt64) {
        if generation == self.generation { startedAtNs = nowNs }
    }

    public mutating func poll(nowNs: UInt64) -> Action {
        guard let start = startedAtNs, nowNs >= start, nowNs - start >= 3_000_000_000 else { return .none }
        startedAtNs = nil
        guard attempts < 2 else { return .exhausted }
        attempts += 1
        return .rebuild
    }
}
