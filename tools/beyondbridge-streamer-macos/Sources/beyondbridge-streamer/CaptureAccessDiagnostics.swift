import ApplicationServices
import CoreGraphics
import Darwin
import Foundation

/// Non-interactive diagnostics from the actual capturing process, not a Terminal-launched probe.
enum CaptureAccessDiagnostics {
    static func log(mode: StreamSessionMode, stage: String, error: Error? = nil) {
        var record: [String: Any] = [
            "mode": mode.rawValue, "stage": stage,
            "pid": getpid(), "parentPID": getppid(), "uid": getuid(), "effectiveUID": geteuid(),
            "executable": Bundle.main.executableURL?.path ?? CommandLine.arguments.first ?? "unknown",
            "bundleIdentifier": Bundle.main.bundleIdentifier ?? "unavailable",
            "os": ProcessInfo.processInfo.operatingSystemVersionString,
            "screenPreflight": CGPreflightScreenCaptureAccess(), "accessibility": AXIsProcessTrusted(),
            "postEventAccess": CGPreflightPostEventAccess()
        ]
        if let error {
            let ns = error as NSError
            record["errorDomain"] = ns.domain
            record["errorCode"] = ns.code
        }
        guard let data = try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]),
              let line = String(data: data, encoding: .utf8) else { return }
        fputs("[capture-access] \(line)\n", stderr)
        fflush(stderr)
    }
}
