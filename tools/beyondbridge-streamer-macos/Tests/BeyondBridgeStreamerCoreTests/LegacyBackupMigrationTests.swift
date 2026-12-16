import Foundation
import XCTest
@testable import BeyondBridgeStreamerCore

final class LegacyBackupMigrationTests: XCTestCase {
    func testRecoveryKeepsOriginalAndDoesNotReplayConsumedBackup() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let old = root.appendingPathComponent("ldq-remote")
        let target = root.appendingPathComponent("beyondbridge/display_topology_backup.json")
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        let source = old.appendingPathComponent(target.lastPathComponent)
        try Data("original".utf8).write(to: source)
        LegacyBackupMigration.recoverFile(to: target, legacyTemporaryName: UUID().uuidString)
        XCTAssertEqual(try Data(contentsOf: target), Data("original".utf8))
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
        try FileManager.default.removeItem(at: target)
        LegacyBackupMigration.recoverFile(to: target, legacyTemporaryName: UUID().uuidString)
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
    }
    func testExistingNewBackupWins() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("beyondbridge/audio_mute_backup.json")
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("new".utf8).write(to: target)
        LegacyBackupMigration.recoverFile(to: target, legacyTemporaryName: UUID().uuidString)
        XCTAssertEqual(try Data(contentsOf: target), Data("new".utf8))
    }
}
