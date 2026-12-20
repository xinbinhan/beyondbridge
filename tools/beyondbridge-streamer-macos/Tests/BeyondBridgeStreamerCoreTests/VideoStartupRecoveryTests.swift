import XCTest
@testable import BeyondBridgeStreamerCore

final class VideoStartupRecoveryTests: XCTestCase {
    func testSlowScreenDiscoveryDoesNotConsumeFallbackFirstFrameBudget() {
        var policy = VideoStartupRecovery()
        let generation = policy.begin(nowNs: 0)
        policy.captureStarting(generation: generation, nowNs: 5_000_000_000)
        XCTAssertEqual(policy.poll(nowNs: 5_100_000_000), .none)
        policy.encodedFrame(generation: generation)
        XCTAssertEqual(policy.poll(nowNs: 100_000_000_000), .none)
    }

    func testMissingEncodedOutputRebuildsTwiceThenStops() {
        var policy = VideoStartupRecovery()
        for attempt in 0..<3 {
            let start = UInt64(attempt) * 4_000_000_000
            _ = policy.begin(nowNs: start)
            XCTAssertEqual(policy.poll(nowNs: start + 2_999_999_999), .none)
            XCTAssertEqual(policy.poll(nowNs: start + 3_000_000_000), attempt < 2 ? .rebuild : .exhausted)
            XCTAssertEqual(policy.poll(nowNs: start + 3_100_000_000), .none)
        }
    }

    func testOnlyOutputFromCurrentEncoderCompletesStartup() {
        var policy = VideoStartupRecovery()
        let old = policy.begin(nowNs: 0)
        let current = policy.begin(nowNs: 1_000_000_000)
        policy.encodedFrame(generation: old)
        XCTAssertEqual(policy.poll(nowNs: 4_000_000_000), .rebuild)
        let replacement = policy.begin(nowNs: 5_000_000_000)
        policy.encodedFrame(generation: current)
        policy.encodedFrame(generation: replacement)
        XCTAssertEqual(policy.poll(nowNs: 100_000_000_000), .none)
    }

    func testNewConfigurationGetsFreshBoundedBudget() {
        var policy = VideoStartupRecovery()
        _ = policy.begin(nowNs: 0)
        XCTAssertEqual(policy.poll(nowNs: 3_000_000_000), .rebuild)
        _ = policy.begin(nowNs: 4_000_000_000)
        XCTAssertEqual(policy.poll(nowNs: 7_000_000_000), .rebuild)
        policy.resetBudget()
        XCTAssertEqual(policy.poll(nowNs: 8_000_000_000), .none)
        _ = policy.begin(nowNs: 8_000_000_000)
        XCTAssertEqual(policy.poll(nowNs: 11_000_000_000), .rebuild)
    }
}
