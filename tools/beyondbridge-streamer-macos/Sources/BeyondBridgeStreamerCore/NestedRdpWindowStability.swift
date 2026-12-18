import Foundation

/// Fullscreen state may change before native window animation finishes.
public struct NestedRdpWindowStability {
    private var last: [Double]?
    private var stableSince: UInt64?
    public init() {}
    public mutating func observe(x: Double, y: Double, width: Double, height: Double,
                                 fullscreen: Bool, expectedFullscreen: Bool, nowNs: UInt64) -> Bool {
        let frame = [x, y, width, height]
        guard frame.allSatisfy({ $0.isFinite }), width >= 100, height >= 100,
              fullscreen == expectedFullscreen else {
            last = nil; stableSince = nil
            return false
        }
        let same = last.map { zip($0, frame).allSatisfy { abs($0 - $1) < 0.5 } } ?? false
        if !same || stableSince.map({ nowNs < $0 }) == true { stableSince = nowNs }
        last = frame
        guard let start = stableSince, nowNs >= start else { return false }
        return nowNs - start >= 120_000_000
    }
}
