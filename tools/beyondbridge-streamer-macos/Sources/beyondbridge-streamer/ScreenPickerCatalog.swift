import AppKit
import CoreGraphics
import ScreenCaptureKit
import Foundation
import Darwin
import BeyondBridgeStreamerCore

struct ScreenPickerRequest: Decodable {
    let requestId: String
    let action: String
    let displayId: UInt32?
    let spaceId: String?

    static func decode(_ data: Data) -> ScreenPickerRequest? {
        guard data.count <= 4096, let request = try? JSONDecoder().decode(Self.self, from: data),
              !request.requestId.isEmpty, request.requestId.utf8.count <= 64,
              request.action == "list" || request.action == "select" else { return nil }
        if request.action == "select" {
            guard let display = request.displayId, display > 0,
                  let space = request.spaceId, UInt64(space) != nil else { return nil }
        }
        return request
    }
}

struct MacSpaceChoice {
    let id: UInt64
    let title: String
    let kind: String
    let active: Bool
}

/// Session-local, bounded preview cache. Listing never switches Spaces to obtain images.
final class ScreenPickerCatalog {
    private let lock = NSLock()
    private var cancelled = false
    private var busy = false
    private var previews: [String: String] = [:]
    private var titles: [String: String] = [:]
    private var previewOrder: [String] = []

    func cancel() { lock.lock(); cancelled = true; previews.removeAll(); titles.removeAll(); lock.unlock() }

    static func response(requestId: String, error: String? = nil, selected: Bool = false,
                         groups: [[String: Any]] = []) -> Data {
        var result: [String: Any] = ["requestId": requestId, "groups": groups, "selected": selected]
        if let error { result["error"] = error }
        return (try? JSONSerialization.data(withJSONObject: result)) ?? Data()
    }

    func list(requestId: String, currentDisplay: UInt32, virtualDisplay: UInt32, privacy: Bool,
              choices: @escaping (UInt32) -> [MacSpaceChoice],
              currentPreview: @escaping (UInt32) -> Data?, send: @escaping (Data) -> Void) {
        lock.lock()
        guard !cancelled, !busy else {
            let stopped = cancelled
            lock.unlock()
            if !stopped { send(Self.response(requestId: requestId, error: "屏幕列表正在刷新，请稍后重试")) }
            return
        }
        busy = true
        lock.unlock()
        Task { [self] in
            defer { lock.lock(); busy = false; lock.unlock() }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
                let ownApp = content.applications.first { $0.processID == getpid() }
                let displays = content.displays.filter {
                    CGDisplayIsActive($0.displayID) != 0 &&
                    (CGDisplayVendorNumber($0.displayID) != DisplayTopologyPolicy.virtualVendorID || $0.displayID == virtualDisplay)
                }.sorted {
                    if (CGDisplayIsBuiltin($0.displayID) != 0) != (CGDisplayIsBuiltin($1.displayID) != 0) {
                        return CGDisplayIsBuiltin($0.displayID) != 0
                    }
                    return $0.displayID < $1.displayID
                }.prefix(8)
                var groups: [[String: Any]] = []
                var thumbnailBudget = 400_000
                var externalIndex = 0
                for display in displays {
                    lock.lock(); let stopped = cancelled; lock.unlock()
                    if stopped { return }
                    let id = display.displayID
                    let virtual = CGDisplayVendorNumber(id) == DisplayTopologyPolicy.virtualVendorID
                    let builtin = CGDisplayIsBuiltin(id) != 0
                    if !virtual && !builtin { externalIndex += 1 }
                    let title = virtual ? "手机适配桌面" : builtin ? "内置显示器" : "外接显示器 \(externalIndex)"
                    var spaces = Array(choices(id).prefix(16))
                    if spaces.isEmpty { spaces = [MacSpaceChoice(id: 0, title: "当前桌面", kind: "desktop", active: true)] }
                    var fresh: String?
                    if #available(macOS 14.0, *), !privacy || virtual || ownApp != nil {
                        let filter = ownApp.map { SCContentFilter(display: display, excludingApplications: [$0], exceptingWindows: []) }
                            ?? SCContentFilter(display: display, excludingWindows: [])
                        let config = SCStreamConfiguration()
                        let ratio = Double(display.width) / Double(max(1, display.height))
                        config.width = ratio >= 1 ? 320 : max(2, Int(320 * ratio))
                        config.height = ratio >= 1 ? max(2, Int(320 / ratio)) : 320
                        config.showsCursor = false
                        if let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config),
                           let jpeg = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.5]),
                           jpeg.count <= 30_000 {
                            fresh = jpeg.base64EncodedString()
                        }
                    }
                    if #unavailable(macOS 14.0), id == currentDisplay,
                       let jpeg = currentPreview(id), jpeg.count <= 30_000 {
                        fresh = jpeg.base64EncodedString()
                    }
                    var items: [[String: Any]] = []
                    let displayBounds = CGDisplayBounds(id)
                    let displayArea = displayBounds.width * displayBounds.height
                    let activeApplication = content.windows.filter { window in
                        guard window.isOnScreen, window.windowLayer == 0,
                              let app = window.owningApplication, app.processID != getpid() else { return false }
                        let overlap = window.frame.intersection(displayBounds)
                        return !overlap.isNull && overlap.width * overlap.height >= displayArea * 0.6
                    }.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height })?.owningApplication?.applicationName
                    for space in spaces {
                        let key = "\(id):\(space.id)"
                        lock.lock()
                        if space.active {
                            if !previewOrder.contains(key) { previewOrder.append(key) }
                            if let fresh { previews[key] = fresh }
                            if space.kind == "fullscreen", let app = activeApplication, !app.isEmpty { titles[key] = String(app.prefix(60)) }
                            while previewOrder.count > 64 {
                                let old = previewOrder.removeFirst()
                                previews.removeValue(forKey: old)
                                titles.removeValue(forKey: old)
                            }
                        }
                        let preview = previews[key]
                        let title = titles[key] ?? space.title
                        lock.unlock()
                        var item: [String: Any] = ["id": String(space.id), "title": title, "kind": space.kind,
                            "isCurrent": id == currentDisplay && space.active, "previewState": "none"]
                        if let preview, preview.utf8.count <= thumbnailBudget {
                            thumbnailBudget -= preview.utf8.count
                            item["thumbnail"] = preview
                            item["previewState"] = space.active && fresh != nil ? "live" : "cached"
                        }
                        items.append(item)
                    }
                    groups.append(["id": id, "title": title, "items": items, "isVirtual": virtual])
                }
                lock.lock(); let stopped = cancelled; lock.unlock()
                if !stopped { send(Self.response(requestId: requestId, groups: groups)) }
            } catch {
                lock.lock(); let stopped = cancelled; lock.unlock()
                if !stopped { send(Self.response(requestId: requestId, error: "读取屏幕列表失败：\(error.localizedDescription)")) }
            }
        }
    }
}
