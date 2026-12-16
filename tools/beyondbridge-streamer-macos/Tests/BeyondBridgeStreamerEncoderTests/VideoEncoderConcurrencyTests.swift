import XCTest
import CoreVideo
import CoreMedia
@testable import beyondbridge_streamer

final class VideoEncoderConcurrencyTests: XCTestCase {
    func testBitrateChangesAndEncodingAcrossPortraitLandscape() throws {
        for (width, height) in [(640, 360), (360, 640), (640, 360)] {
            let output = expectation(description: "encoded output \(width)x\(height)")
            output.assertForOverFulfill = false
            let encoder = try VideoEncoder(width: width, height: height, fps: 60,
                bitrateBps: 2_000_000, preferHEVC: false) { _, _, _, _, bytes in
                    if !bytes.isEmpty { output.fulfill() }
                }
            defer { encoder.close() }
            var buffer: CVPixelBuffer?
            XCTAssertEqual(CVPixelBufferCreate(kCFAllocatorDefault, width, height,
                kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer), kCVReturnSuccess)
            let pixels = try XCTUnwrap(buffer)
            CVPixelBufferLockBaseAddress(pixels, [])
            if let base = CVPixelBufferGetBaseAddress(pixels) {
                memset(base, 64, CVPixelBufferGetBytesPerRow(pixels) * height)
            }
            CVPixelBufferUnlockBaseAddress(pixels, [])
            let group = DispatchGroup()
            group.enter()
            DispatchQueue.global().async {
                defer { group.leave() }
                for frame in 0..<24 {
                    encoder.encode(pixelBuffer: pixels, pts: CMTime(value: Int64(frame), timescale: 60), forceKeyFrame: frame % 6 == 0)
                }
            }
            group.enter()
            DispatchQueue.global().async {
                defer { group.leave() }
                for step in 0..<24 { encoder.setBitrate(1_000_000 + step * 100_000) }
            }
            XCTAssertEqual(group.wait(timeout: .now() + 10), .success, "VT operations stalled during bitrate updates")
            wait(for: [output], timeout: 5)
            encoder.close()
        }
    }
}
