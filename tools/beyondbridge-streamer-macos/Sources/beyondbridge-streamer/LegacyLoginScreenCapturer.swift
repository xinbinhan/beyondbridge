import CBeyondBridgeMacVDD
import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation
import Darwin
import BeyondBridgeStreamerCore

/// macOS 13 LoginWindow only. Uses the OS's existing screenshot permission.
final class LegacyLoginScreenCapturer: VideoCaptureSource {
    let geometry: DisplayGeometryInfo
    private let output: (CVPixelBuffer, CMTime) -> Void
    private let lock = NSLock()
    private var stopped = false
    private var buffer: CVPixelBuffer?
    private var worker: Thread?

    static func geometry(displayID: CGDirectDisplayID, width: Int, height: Int) throws -> DisplayGeometryInfo {
        let bounds = CGDisplayBounds(displayID)
        let w = CGDisplayPixelsWide(displayID), h = CGDisplayPixelsHigh(displayID)
        guard CGDisplayIsActive(displayID) != 0, w > 1, h > 1, !bounds.isEmpty else {
            throw NSError(domain: "BeyondBridgeLegacyCapture", code: -1,
                userInfo: [NSLocalizedDescriptionKey: "physical login display unavailable"])
        }
        let size = DisplayMath.resolveStreamDimensions(displayPixelW: w, displayPixelH: h,
            requestedW: width, requestedH: height)
        return DisplayGeometryInfo(displayID: displayID, boundsPts: bounds, pixelWidth: w, pixelHeight: h,
            streamWidth: size.width, streamHeight: size.height)
    }
    init(geometry: DisplayGeometryInfo, output: @escaping (CVPixelBuffer, CMTime) -> Void) {
        self.geometry = geometry; self.output = output
    }
    private func capture() -> CVPixelBuffer? {
        guard let image = BeyondBridgeCopyLegacyDisplayImage(geometry.displayID) else { return nil }
        var value: CVPixelBuffer?
        let attrs = [kCVPixelBufferCGImageCompatibilityKey: true,
                     kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary
        guard CVPixelBufferCreate(kCFAllocatorDefault, geometry.streamWidth, geometry.streamHeight,
            kCVPixelFormatType_32BGRA, attrs, &value) == kCVReturnSuccess, let value else { return nil }
        CVPixelBufferLockBaseAddress(value, [])
        defer { CVPixelBufferUnlockBaseAddress(value, []) }
        let flags = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(value),
            width: geometry.streamWidth, height: geometry.streamHeight, bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(value), space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: flags) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: geometry.streamWidth, height: geometry.streamHeight))
        return value
    }
    private func emit(_ value: CVPixelBuffer) {
        lock.lock()
        let allowed = !stopped
        if allowed { buffer = value }
        lock.unlock()
        if allowed { output(value, CMTime(value: Int64(DispatchTime.now().uptimeNanoseconds), timescale: 1_000_000_000)) }
    }
    func start() throws {
        guard let first = capture() else {
            throw NSError(domain: "BeyondBridgeLegacyCapture", code: -2,
                userInfo: [NSLocalizedDescriptionKey: "macOS 13 system login screenshot unavailable or denied"])
        }
        emit(first)
        let thread = Thread { [weak self] in
            guard let self else { return }
            while true {
                self.lock.lock(); let done = self.stopped; self.lock.unlock()
                if done { return }
                autoreleasepool { if let image = self.capture() { self.emit(image) } }
                usleep(100_000)
            }
        }
        thread.name = "beyondbridge-legacy-login-capture"
        worker = thread
        thread.start()
        fputs("[login-capture] macOS 13 legacy physical login capture started\n", stderr)
    }
    func stop() { lock.lock(); stopped = true; buffer = nil; worker = nil; lock.unlock() }
    func hasEmittedAnyFrame() -> Bool { lock.lock(); defer { lock.unlock() }; return buffer != nil }
    func replayCachedFrameIfAvailable() -> Bool {
        lock.lock(); let value = stopped ? nil : buffer; lock.unlock()
        guard let value else { return false }
        emit(value); return true
    }
}
