import ApplicationServices
import CoreGraphics
import Darwin
import Foundation
import BeyondBridgeStreamerCore

/// Reads the Dock's space order, but performs transitions through native keyboard events.
/// Direct CGS space setters can desynchronize full-screen windows from the compositor.
final class SpaceSwitcher {
    private struct Snapshot {
        let ids: [UInt64]
        let current: UInt64
        let kinds: [UInt64: Int]
    }

    private let queue = DispatchQueue(label: "com.beyondbridge.streamer.spaces", qos: .userInitiated)
    private let lock = NSLock()
    private var cancelled = false
    private var pending = false
    private let input: InputInjector
    private let refreshFullscreen: (UInt32) -> Void
    private let switchDisplay: (UInt32) -> Void
    private let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)

    init(input: InputInjector, refreshFullscreen: @escaping (UInt32) -> Void, switchDisplay: @escaping (UInt32) -> Void) {
        self.input = input
        self.refreshFullscreen = refreshFullscreen
        self.switchDisplay = switchDisplay
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    private var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func next(geometry: DisplayGeometryInfo) {
        lock.lock()
        guard !cancelled, !pending else { lock.unlock(); return }
        pending = true
        lock.unlock()
        queue.async { [self] in
            defer { lock.lock(); pending = false; lock.unlock() }
            guard !isCancelled else { return }
            // Match normal remote keyboard injection: let macOS enforce the actual
            // event-post permission rather than turning an AX preflight into a no-op.
            // TCC responsibility can belong to the containing app/session agent.
            input.ensureAccessibilityWarningLogged()
            if !AXIsProcessTrusted() {
                fputs("[spaces] 辅助功能预检未通过，尝试注入并验证实际切换结果；若失败请检查 BB远控权限\n", stderr)
            }
            input.injectMouseMove(geometry: geometry,
                                  x: UInt16(max(0, geometry.streamWidth / 2)),
                                  y: UInt16(max(0, geometry.streamHeight / 2)))
            guard let initial = snapshot(displayID: geometry.displayID) else {
                if !isCancelled { input.sendSpaceShortcut(direction: 1) }
                fputs("[spaces] 空间列表不可用，已发送 Control+Right\n", stderr)
                return
            }
            fputs("[spaces] display=\(geometry.displayID) current=\(initial.current) ordered=\(initial.ids) source=HIDSystemState\n", stderr)
            let displays = CGDisplayVendorNumber(geometry.displayID) == DisplayTopologyPolicy.virtualVendorID
                ? [geometry.displayID] : MacVirtualDisplayManager.activePhysicalDisplayIDs()
            let decision = MacScreenCyclePolicy.next(
                displayIDs: displays,
                currentDisplay: geometry.displayID, mainDisplay: CGMainDisplayID(),
                spaceIDs: initial.ids, currentSpace: initial.current)
            switch decision {
            case .display(let target):
                fputs("[spaces] 切换采集显示器 \(geometry.displayID) -> \(target)\n", stderr)
                switchDisplay(target)
            case .spaces(let steps):
                move(steps: steps, geometry: geometry)
            }
        }
    }

    func first(geometry: DisplayGeometryInfo) {
        queue.async { [self] in
            guard !isCancelled, let current = snapshot(displayID: geometry.displayID) else { return }
            input.injectMouseMove(geometry: geometry, x: UInt16(geometry.streamWidth / 2), y: UInt16(geometry.streamHeight / 2))
            move(steps: MacScreenCyclePolicy.firstSteps(spaceIDs: current.ids, currentSpace: current.current), geometry: geometry)
        }
    }

    @discardableResult
    private func move(steps: [Int], geometry: DisplayGeometryInfo) -> Bool {
        var destination: UInt64?
        for direction in steps {
            guard !isCancelled, let before = snapshot(displayID: geometry.displayID),
                  let index = before.ids.firstIndex(of: before.current) else { return false }
            let targetIndex = index + direction
            guard before.ids.indices.contains(targetIndex) else { return false }
            let target = before.ids[targetIndex]
            destination = target
            guard input.sendSpaceShortcut(direction: direction) else {
                fputs("[spaces] 无法创建硬件键盘事件\n", stderr)
                return false
            }
            var arrived = false
            // Wait for each native animation before issuing the next step of a wrap.
            for _ in 0..<60 {
                guard !isCancelled else { return false }
                Thread.sleep(forTimeInterval: 0.05)
                if snapshot(displayID: geometry.displayID)?.current == target {
                    arrived = true
                    let outerFullscreen = NestedRdpDisplayPolicy.refreshAfterSpaceChange(
                        moved: true, fullscreen: before.kinds[target] == 4,
                        virtual: CGDisplayVendorNumber(geometry.displayID) == DisplayTopologyPolicy.virtualVendorID,
                        width: Int(geometry.streamWidth), height: Int(geometry.streamHeight))
                    // The focused-window refresh below already verifies its own animation.
                    Thread.sleep(forTimeInterval: outerFullscreen ? 0.2 : 0.6)
                    break
                }
            }
            guard arrived else {
                fputs("[spaces] 未确认桌面切换，请检查 Mission Control 的 Control+左右方向键快捷键\n", stderr)
                return false
            }
        }
        // Only refresh the final destination, never Spaces visited en route.
        let id = geometry.displayID
        if !isCancelled, let destination, let final = snapshot(displayID: id),
           NestedRdpDisplayPolicy.refreshAfterSpaceChange(moved: final.current == destination,
               fullscreen: final.kinds[destination] == 4,
               virtual: CGDisplayVendorNumber(id) == DisplayTopologyPolicy.virtualVendorID,
               width: Int(geometry.streamWidth), height: Int(geometry.streamHeight)) {
            refreshFullscreen(id)
        }
        fputs("[spaces] 桌面/全屏空间切换完成 display=\(geometry.displayID)\n", stderr)
        return true
    }

    func choices(displayID: UInt32) -> [MacSpaceChoice] {
        guard let snapshot = snapshot(displayID: displayID) else { return [] }
        var desktop = 0
        var fullscreen = 0
        return snapshot.ids.map { id in
            let full = snapshot.kinds[id] == 4
            if full { fullscreen += 1 } else { desktop += 1 }
            return MacSpaceChoice(id: id, title: full ? "全屏应用 \(fullscreen)" : "桌面 \(desktop)",
                                  kind: full ? "fullscreen" : "desktop", active: id == snapshot.current)
        }
    }

    func select(spaceID: UInt64, geometry: DisplayGeometryInfo, completion: @escaping (Bool) -> Void) {
        lock.lock()
        guard !cancelled, !pending else { lock.unlock(); completion(false); return }
        pending = true
        lock.unlock()
        queue.async { [self] in
            defer { lock.lock(); pending = false; lock.unlock() }
            guard !isCancelled else { completion(false); return }
            if spaceID == 0 { completion(true); return }
            guard let current = snapshot(displayID: geometry.displayID),
                  let steps = MacScreenCyclePolicy.selectionSteps(spaceIDs: current.ids, current: current.current, target: spaceID)
                else { completion(false); return }
            input.injectMouseMove(geometry: geometry, x: UInt16(geometry.streamWidth / 2), y: UInt16(geometry.streamHeight / 2))
            completion(move(steps: steps, geometry: geometry))
        }
    }

    private func snapshot(displayID: CGDirectDisplayID) -> Snapshot? {
        guard let skyLight,
              let connectionSymbol = dlsym(skyLight, "CGSMainConnectionID"),
              let spacesSymbol = dlsym(skyLight, "CGSCopyManagedDisplaySpaces") else { return nil }
        typealias Connection = @convention(c) () -> Int32
        typealias CopySpaces = @convention(c) (Int32, CFString?) -> Unmanaged<CFArray>?
        let connection = unsafeBitCast(connectionSymbol, to: Connection.self)()
        guard let array = unsafeBitCast(spacesSymbol, to: CopySpaces.self)(connection, nil)?.takeRetainedValue() else { return nil }
        let groups = (array as NSArray).compactMap { $0 as? NSDictionary }
        let uuid = CGDisplayCreateUUIDFromDisplayID(displayID).map {
            CFUUIDCreateString(nil, $0.takeRetainedValue()) as String
        }
        let group = groups.first { ($0["Display Identifier"] as? String)?.uppercased() == uuid?.uppercased() }
            ?? groups.first { ($0["Display Identifier"] as? String) == "Main" }
        guard let group, let current = group["Current Space"] as? NSDictionary,
              let currentID = (current["ManagedSpaceID"] as? NSNumber)?.uint64Value
                ?? (current["id64"] as? NSNumber)?.uint64Value,
              let spaces = group["Spaces"] as? [NSDictionary] else { return nil }
        let ids = spaces.compactMap { space -> UInt64? in
            let kind = (space["type"] as? NSNumber)?.intValue ?? 0
            guard kind == 0 || kind == 4 else { return nil }
            return (space["ManagedSpaceID"] as? NSNumber)?.uint64Value
                ?? (space["id64"] as? NSNumber)?.uint64Value
        }
        let kinds = Dictionary(spaces.compactMap { space -> (UInt64, Int)? in
            guard let id = (space["ManagedSpaceID"] as? NSNumber)?.uint64Value ?? (space["id64"] as? NSNumber)?.uint64Value else { return nil }
            return (id, (space["type"] as? NSNumber)?.intValue ?? 0)
        }, uniquingKeysWith: { first, _ in first })
        return Snapshot(ids: ids, current: currentID, kinds: kinds)
    }

    deinit { if let skyLight { dlclose(skyLight) } }
}
