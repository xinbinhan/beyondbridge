import AppKit
import ApplicationServices
import BeyondBridgeStreamerCore

/// Windows App can retain an invalid drawable after an existing display changes
/// between a foldable's inner and outer aspect ratios. Re-layout only its focused
/// session window after the final mode settles; leave both remote connections alive.
final class NestedRdpDisplayRefresh {
    private let lock = NSLock()
    private var generation: UInt64 = 0
    private var inFlight = false // Main queue only.

    func cancel() {
        lock.lock(); generation &+= 1; lock.unlock()
        // An already started size/fullscreen pulse must still restore its window.
    }

    func schedule(displayID: CGDirectDisplayID) {
        lock.lock(); generation &+= 1; let request = generation; lock.unlock()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { [self] in
            refresh(displayID: displayID, request: request)
        }
    }

    private func isCurrent(_ request: UInt64) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return generation == request
    }

    private func focusedWindow(_ app: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private func isSameFocusedWindow(_ window: AXUIElement, app: AXUIElement, pid: pid_t) -> Bool {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let current = focusedWindow(app) else { return false }
        return CFEqual(current, window)
    }

    private func isFullScreen(_ window: AXUIElement) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &value) == .success else { return false }
        return (value as? Bool) == true
    }

    private func windowRect(_ window: AXUIElement) -> CGRect? {
        var position: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &size) == .success,
              let position, let size, CFGetTypeID(position) == AXValueGetTypeID(),
              CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero, dimensions = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
              AXValueGetValue(size as! AXValue, .cgSize, &dimensions) else { return nil }
        return CGRect(origin: point, size: dimensions)
    }

    private func setSize(_ size: CGSize, window: AXUIElement) -> Bool {
        var size = size
        guard let value = AXValueCreate(.cgSize, &size) else { return false }
        return AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value) == .success
    }

    private func refresh(displayID: CGDirectDisplayID, request: UInt64) {
        guard isCurrent(request), CGDisplayIsActive(displayID) != 0,
              !SessionState.current().isLockedOrPreLogin else { return }
        if inFlight {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [self] in
                refresh(displayID: displayID, request: request)
            }
            return
        }
        guard let running = NSWorkspace.shared.frontmostApplication,
              NestedRdpDisplayPolicy.isNestedRdpClient(running.bundleIdentifier) else { return }
        let app = AXUIElementCreateApplication(running.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.4)
        guard let window = focusedWindow(app), let rect = windowRect(window),
              rect.width >= 100, rect.height >= 100 else {
            fputs("[nested-rdp-display] focused window unavailable; check accessibility permission display=\(displayID)\n", stderr)
            return
        }
        let overlap = rect.intersection(CGDisplayBounds(displayID))
        guard !overlap.isNull, overlap.width * overlap.height >= rect.width * rect.height * 0.5 else { return }
        let pid = running.processIdentifier
        let fullScreen = isFullScreen(window)
        inFlight = true
        if fullScreen {
            // Match the manual recovery that succeeds: exit then restore this
            // window's native fullscreen state, without quitting or reconnecting RDP.
            guard AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanFalse) == .success else {
                inFlight = false
                fputs("[nested-rdp-display] fullscreen refresh unavailable display=\(displayID)\n", stderr)
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.95) { [self] in
                restoreFullscreen(window: window, app: app, pid: pid, displayID: displayID, retry: true)
            }
        } else {
            let nudged = CGSize(width: max(100, rect.width - 2), height: max(100, rect.height - 2))
            guard setSize(nudged, window: window) else { inFlight = false; return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [self] in
                defer { inFlight = false }
                // Don't overwrite a user resize, focus change, or fullscreen action.
                guard isSameFocusedWindow(window, app: app, pid: pid), !isFullScreen(window),
                      let current = windowRect(window), abs(current.width - nudged.width) < 1,
                      abs(current.height - nudged.height) < 1 else { return }
                let bounds = CGDisplayBounds(displayID)
                let restored = CGSize(width: min(rect.width, max(100, bounds.width)),
                                      height: min(rect.height, max(100, bounds.height)))
                let ok = setSize(restored, window: window)
                fputs("[nested-rdp-display] window layout refreshed display=\(displayID) restored=\(ok)\n", stderr)
            }
        }
    }

    private func restoreFullscreen(window: AXUIElement, app: AXUIElement, pid: pid_t,
                                   displayID: CGDirectDisplayID, retry: Bool) {
        guard isSameFocusedWindow(window, app: app, pid: pid) else { inFlight = false; return }
        let ok = isFullScreen(window)
            || AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanTrue) == .success
        if ok {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) { [self] in
                guard isSameFocusedWindow(window, app: app, pid: pid) else { inFlight = false; return }
                if !isFullScreen(window) && retry {
                    restoreFullscreen(window: window, app: app, pid: pid, displayID: displayID, retry: false)
                    return
                }
                inFlight = false
                fputs("[nested-rdp-display] fullscreen layout refreshed display=\(displayID) restored=\(isFullScreen(window))\n", stderr)
            }
            return
        }
        if !ok && retry {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
                restoreFullscreen(window: window, app: app, pid: pid, displayID: displayID, retry: false)
            }
            return
        }
        inFlight = false
        fputs("[nested-rdp-display] fullscreen layout refreshed display=\(displayID) restored=\(ok)\n", stderr)
    }
}
