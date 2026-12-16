import Foundation

/// Pure selection policy: prefer the requested logical desktop, then sharp backing and native refresh.
public struct PhysicalDisplayMode: Equatable {
    public let id: Int32
    public let width: Int
    public let height: Int
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let refreshRate: Double

    public init(id: Int32, width: Int, height: Int, pixelWidth: Int, pixelHeight: Int, refreshRate: Double) {
        self.id = id; self.width = width; self.height = height
        self.pixelWidth = pixelWidth; self.pixelHeight = pixelHeight; self.refreshRate = refreshRate
    }
}

public enum PhysicalDisplayModePolicy {
    public static func select(modes: [PhysicalDisplayMode], requestedWidth: Int, requestedHeight: Int,
                              scalePercent: Int, original: PhysicalDisplayMode) -> PhysicalDisplayMode? {
        if requestedWidth <= 0 && requestedHeight <= 0 && scalePercent <= 0,
           let native = modes.first(where: { $0.id == original.id && $0.width == original.width
               && $0.height == original.height && $0.pixelWidth == original.pixelWidth
               && $0.pixelHeight == original.pixelHeight }) { return native }
        let scale = Double(scalePercent > 0 ? max(100, min(300, scalePercent)) : 100) / 100
        let targetW = Double(requestedWidth > 0 ? requestedWidth : original.pixelWidth) / scale
        let targetH = Double(requestedHeight > 0 ? requestedHeight : original.pixelHeight) / scale
        let preferHiDPI = scale > 1.1 || original.pixelWidth > original.width
        let valid = modes.filter { $0.width >= 320 && $0.height >= 240 && $0.pixelWidth >= $0.width
            && $0.pixelHeight >= $0.height && $0.refreshRate.isFinite }
        func score(_ mode: PhysicalDisplayMode) -> Double {
            let size = abs(log(Double(mode.width) / max(1, targetW))) + abs(log(Double(mode.height) / max(1, targetH)))
            let aspect = abs(log((Double(mode.width) / Double(mode.height)) / (max(1, targetW) / max(1, targetH))))
            let hiDPI = mode.pixelWidth > mode.width
            let backingPenalty = hiDPI == preferHiDPI ? 0.0 : 0.02
            let refreshPenalty = mode.refreshRate > 0 && original.refreshRate > 0
                ? min(0.01, abs(mode.refreshRate - original.refreshRate) / 10000) : 0
            return size + aspect * 2 + backingPenalty + refreshPenalty
        }
        return valid.min {
            let a = score($0), b = score($1)
            return abs(a - b) > 0.000001 ? a < b : $0.id < $1.id
        }
    }
}
