import AppKit
import ApplicationServices

/// In-memory references to windows that existed before this remote session.
/// Never matches a replacement window by title, opens apps, or closes new windows.
final class OriginalWindowLayout {
    private struct Entry {
        let window: AXUIElement
        let frame: CGRect
        let screen: CGDirectDisplayID
        let screenBounds: CGRect
        let fullscreen: Bool?
        let minimized: Bool?
    }
    private var captured = false // Main queue only.
    private var entries: [Entry] = []

    private func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else { return nil }
        return result
    }

    private func rect(_ window: AXUIElement) -> CGRect? {
        guard let p = value(window, kAXPositionAttribute), let s = value(window, kAXSizeAttribute),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var position = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &position),
              AXValueGetValue(s as! AXValue, .cgSize, &size), size.width >= 80, size.height >= 60 else { return nil }
        return CGRect(origin: position, size: size)
    }

    func captureOnce() {
        let work = { [self] in
            guard !captured, !SessionState.current().isLockedOrPreLogin else { return }
            captured = true
            let screens = MacVirtualDisplayManager.activePhysicalDisplayIDs().map { ($0, CGDisplayBounds($0)) }
            let deadline = DispatchTime.now().uptimeNanoseconds + 1_200_000_000
            for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app.processIdentifier != getpid() {
                if DispatchTime.now().uptimeNanoseconds > deadline || entries.count >= 64 { break }
                let element = AXUIElementCreateApplication(app.processIdentifier)
                AXUIElementSetMessagingTimeout(element, 0.15)
                guard let windows = value(element, kAXWindowsAttribute) as? [AXUIElement] else { continue }
                for window in windows {
                    if DispatchTime.now().uptimeNanoseconds > deadline || entries.count >= 64 { break }
                    AXUIElementSetMessagingTimeout(window, 0.15)
                    guard let frame = rect(window), let screen = screens.max(by: {
                        let a = frame.intersection($0.1), b = frame.intersection($1.1)
                        return max(0, a.width * a.height) < max(0, b.width * b.height)
                    }), frame.intersects(screen.1) else { continue }
                    entries.append(Entry(window: window, frame: frame, screen: screen.0, screenBounds: screen.1,
                        fullscreen: value(window, "AXFullScreen") as? Bool,
                        minimized: value(window, kAXMinimizedAttribute) as? Bool))
                }
            }
            fputs("[window-layout] captured original window states count=\(entries.count)\n", stderr)
        }
        if Thread.isMainThread { work() } else { DispatchQueue.main.sync(execute: work) }
    }

    func restore(permanently: Bool) {
        let finished = DispatchSemaphore(value: 0)
        let work = { [self] in
            let saved = entries
            if permanently { entries = []; captured = false }
            guard !saved.isEmpty else { finished.signal(); return }
            let deadline = DispatchTime.now().uptimeNanoseconds + 1_200_000_000
            func pass(_ remaining: Int) {
                let physical = MacVirtualDisplayManager.activePhysicalDisplayIDs()
                for entry in saved {
                    if DispatchTime.now().uptimeNanoseconds > deadline { break }
                    guard rect(entry.window) != nil,
                          let screen = physical.contains(entry.screen) ? entry.screen : physical.first else { continue }
                    let bounds = CGDisplayBounds(screen)
                    let currentlyFull = (value(entry.window, "AXFullScreen") as? Bool) == true
                    // Exit a changed fullscreen workspace before placing the window.
                    if let originalFull = entry.fullscreen,
                        currentlyFull && (!originalFull || !(rect(entry.window)?.intersects(bounds) ?? false)) {
                        _ = AXUIElementSetAttributeValue(entry.window, "AXFullScreen" as CFString, kCFBooleanFalse)
                        continue
                    }
                    if !currentlyFull {
                        var size = CGSize(width: min(entry.frame.width, bounds.width), height: min(entry.frame.height, bounds.height))
                        var point = CGPoint(x: max(bounds.minX, min(bounds.maxX - size.width, bounds.minX + entry.frame.minX - entry.screenBounds.minX)),
                                            y: max(bounds.minY, min(bounds.maxY - size.height, bounds.minY + entry.frame.minY - entry.screenBounds.minY)))
                        if let p = AXValueCreate(.cgPoint, &point), let s = AXValueCreate(.cgSize, &size) {
                            _ = AXUIElementSetAttributeValue(entry.window, kAXSizeAttribute as CFString, s)
                            _ = AXUIElementSetAttributeValue(entry.window, kAXPositionAttribute as CFString, p)
                        }
                        if entry.fullscreen == true {
                            _ = AXUIElementSetAttributeValue(entry.window, "AXFullScreen" as CFString, kCFBooleanTrue)
                        }
                    }
                    if let minimized = entry.minimized {
                        _ = AXUIElementSetAttributeValue(entry.window, kAXMinimizedAttribute as CFString,
                            minimized ? kCFBooleanTrue : kCFBooleanFalse)
                    }
                }
                if remaining > 0 && DispatchTime.now().uptimeNanoseconds < deadline {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { pass(remaining - 1) }
                } else {
                    fputs("[window-layout] original window restoration finished count=\(saved.count)\n", stderr)
                    finished.signal()
                }
            }
            pass(2)
        }
        if Thread.isMainThread { work() }
        else {
            DispatchQueue.main.async(execute: work)
            _ = finished.wait(timeout: .now() + 1.6)
        }
    }
}
