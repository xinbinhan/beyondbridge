import Foundation

public enum LegacyBackupMigration {
    /// Called in the user's session before startup recovery; never replaces an
    /// active new-format backup or follows a symbolic-link source.
    public static func recoverFile(to target: URL, legacyTemporaryName: String) {
        let fm = FileManager.default
        let marker = target.appendingPathExtension("legacy-consumed")
        guard !fm.fileExists(atPath: marker.path) else { return }
        if fm.fileExists(atPath: target.path) {
            try? Data().write(to: marker, options: .atomic)
            return
        }
        let oldSibling = target.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("ldq-remote", isDirectory: true).appendingPathComponent(target.lastPathComponent)
        let oldTemporary = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true).appendingPathComponent(legacyTemporaryName)
        for source in [oldSibling, oldTemporary] {
            guard let values = try? source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                  values.isRegularFile == true, values.isSymbolicLink != true else { continue }
            do {
                try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.copyItem(at: source, to: target)
                try Data().write(to: marker, options: .atomic)
                return
            } catch { continue }
        }
    }
}
