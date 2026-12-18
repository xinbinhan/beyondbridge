import AppKit
import ApplicationServices
import BeyondBridgeStreamerCore

/// Windows App can retain an invalid drawable after an existing display changes
/// between a foldable's inner and outer aspect ratios. Re-layout only its focused
/// session window after the final mode settles; leave both remote connections alive.
final class NestedRdpDisplayRefresh {
    private let lock = NSLock()
    private var generation: UInt64 = 0
    private var closing = false
    private var inFlight = false // Main queue only.
    private var captureReady: (id: UInt64, semaphore: DispatchSemaphore)?

    func cancel(abandonInFlight: Bool = false) {
        lock.lock(); generation &+= 1
        closing = closing || abandonInFlight
        let ready = captureReady; captureReady = nil
        lock.unlock()
        ready?.semaphore.signal()
        // An already started size/fullscreen pulse must still restore its window.
    }

    func refreshBeforeCapture(displayID: CGDirectDisplayID, folded: Bool) {
        let semaphore = DispatchSemaphore(value: 0)
        lock.lock(); generation &+= 1; let request = generation
        let previous = captureReady
        captureReady = (request, semaphore)
        lock.unlock()
        previous?.semaphore.signal()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [self] in
            refresh(displayID: displayID, request: request, folded: folded)
        }
        guard !Thread.isMainThread else { return }
        if semaphore.wait(timeout: .now() + 2.4) == .timedOut {
            lock.lock()
            if generation == request { generation &+= 1; captureReady = nil }
            lock.unlock()
            fputs("[nested-rdp-display] capture hold timed out; resuming live video display=\(displayID)\n", stderr)
        }
    }

    private func releaseCapture(_ request: UInt64) {
        lock.lock()
        let ready = captureReady?.id == request ? captureReady?.semaphore : nil
        if ready != nil { captureReady = nil }
        lock.unlock()
        ready?.signal()
    }

    private func finish(_ request: UInt64) {
        inFlight = false
        releaseCapture(request)
    }

    private func isCurrent(_ request: UInt64) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return generation == request
    }

    private var isClosing: Bool {
        lock.lock(); defer { lock.unlock() }
        return closing
    }

    private func focusedWindow(_ app: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let window = value as! AXUIElement
        AXUIElementSetMessagingTimeout(window, 0.2)
        return window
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

    private func refresh(displayID: CGDirectDisplayID, request: UInt64, folded: Bool) {
        guard !isClosing, isCurrent(request), CGDisplayIsActive(displayID) != 0,
              !SessionState.current().isLockedOrPreLogin else { releaseCapture(request); return }
        if inFlight {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [self] in
                refresh(displayID: displayID, request: request, folded: folded)
            }
            return
        }
        guard let running = NSWorkspace.shared.frontmostApplication,
              NestedRdpDisplayPolicy.isNestedRdpClient(running.bundleIdentifier) else { releaseCapture(request); return }
        let app = AXUIElementCreateApplication(running.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.4)
        guard let window = focusedWindow(app), let rect = windowRect(window),
              rect.width >= 100, rect.height >= 100 else {
            fputs("[nested-rdp-display] focused window unavailable; check accessibility permission display=\(displayID)\n", stderr)
            releaseCapture(request)
            return
        }
        let bounds = CGDisplayBounds(displayID)
        guard NestedRdpDisplayPolicy.overlapsTarget(rect, bounds) else { releaseCapture(request); return }
        let pid = running.processIdentifier
        let fullScreen = isFullScreen(window)
        inFlight = true
        if fullScreen {
            // Only cycle native fullscreen on a transition to a narrow outer display.
            if folded, isCurrent(request),
               isSameFocusedWindow(window, app: app, pid: pid),
               AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanFalse) == .success {
                awaitWindow(window, app: app, pid: pid, fullscreen: false, budget: 0.75) { [self] settled in
                    let restore = { [self] in
                        restoreFullscreen(window: window, app: app, pid: pid, displayID: displayID, request: request, retry: true)
                    }
                    // A Space transition may briefly report the old inner-screen frame.
                    // Give Windows App a distinct portrait resize before native fullscreen.
                    guard settled, isCurrent(request), !isClosing,
                          !SessionState.current().isLockedOrPreLogin,
                          isSameFocusedWindow(window, app: app, pid: pid), !isFullScreen(window),
                          CGDisplayIsActive(displayID) != 0, CGDisplayBounds(displayID) == bounds,
                          let current = windowRect(window),
                          let target = NestedRdpDisplayPolicy.intermediateSize(current: current.size, display: bounds.size),
                          setSize(target, window: window) else { restore(); return }
                    awaitWindow(window, app: app, pid: pid, fullscreen: false, budget: 0.45,
                                expectedSize: target) { [self] stable in
                        let actual = windowRect(window)?.size ?? .zero
                        fputs("[nested-rdp-display] portrait resize target=\(target) actual=\(actual) stable=\(stable)\n", stderr)
                        restore()
                    }
                }
                return
            }
            awaitWindow(window, app: app, pid: pid, fullscreen: true, budget: 0.9,
                        expectedBounds: CGDisplayBounds(displayID)) { [self] stable in
                fputs("[nested-rdp-display] native fullscreen layout observed display=\(displayID) stable=\(stable)\n", stderr)
                finish(request)
            }
        } else {
            let nudged = CGSize(width: max(100, rect.width - 2), height: max(100, rect.height - 2))
            guard isCurrent(request), isSameFocusedWindow(window, app: app, pid: pid), setSize(nudged, window: window) else { finish(request); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [self] in
                // Undo only our own nudge, never a user resize or fullscreen action.
                guard !isClosing, !SessionState.current().isLockedOrPreLogin, !isFullScreen(window),
                      let current = windowRect(window), abs(current.width - nudged.width) < 1,
                      abs(current.height - nudged.height) < 1 else { finish(request); return }
                let bounds = CGDisplayBounds(displayID)
                let restored = !folded || !isSameFocusedWindow(window, app: app, pid: pid) ? rect.size : CGSize(width: min(rect.width, max(100, bounds.width)),
                                      height: min(rect.height, max(100, bounds.height)))
                guard setSize(restored, window: window) else { finish(request); return }
                awaitWindow(window, app: app, pid: pid, fullscreen: false, budget: 0.35) { [self] stable in
                    fputs("[nested-rdp-display] window ready before capture display=\(displayID) stable=\(stable)\n", stderr)
                    finish(request)
                }
            }
        }
    }

    private func restoreFullscreen(window: AXUIElement, app: AXUIElement, pid: pid_t,
                                   displayID: CGDirectDisplayID, request: UInt64, retry: Bool) {
        guard !isClosing, !SessionState.current().isLockedOrPreLogin else { finish(request); return }
        // Space animations may temporarily remove AX focus. Never target a replacement window.
        guard isSameFocusedWindow(window, app: app, pid: pid) else {
            if retry {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [self] in
                    restoreFullscreen(window: window, app: app, pid: pid, displayID: displayID, request: request, retry: false)
                }
            } else { finish(request) }
            return
        }
        let ok = isFullScreen(window)
            || AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, kCFBooleanTrue) == .success
        if ok {
            awaitWindow(window, app: app, pid: pid, fullscreen: true, budget: 0.7, expectedBounds: CGDisplayBounds(displayID)) { [self] stable in
                if !stable && retry && isSameFocusedWindow(window, app: app, pid: pid) {
                    restoreFullscreen(window: window, app: app, pid: pid, displayID: displayID, request: request, retry: false)
                    return
                }
                fputs("[nested-rdp-display] fullscreen ready before capture display=\(displayID) stable=\(stable)\n", stderr)
                finish(request)
            }
            return
        }
        if !ok && retry {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [self] in
                restoreFullscreen(window: window, app: app, pid: pid, displayID: displayID, request: request, retry: false)
            }
            return
        }
        finish(request)
        fputs("[nested-rdp-display] fullscreen layout refreshed display=\(displayID) restored=\(ok)\n", stderr)
    }

    private func awaitWindow(_ window: AXUIElement, app: AXUIElement, pid: pid_t,
                             fullscreen: Bool, budget: Double, expectedBounds: CGRect? = nil, expectedSize: CGSize? = nil,
                             done: @escaping (Bool) -> Void) {
        let deadline = DispatchTime.now().uptimeNanoseconds + UInt64(budget * 1_000_000_000)
        var stability = NestedRdpWindowStability()
        func poll() {
            guard !isClosing else { done(false); return }
            guard isSameFocusedWindow(window, app: app, pid: pid) else {
                stability = NestedRdpWindowStability()
                if DispatchTime.now().uptimeNanoseconds >= deadline { done(false) }
                else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { poll() } }
                return
            }
            let now = DispatchTime.now().uptimeNanoseconds
            let frame = windowRect(window)
            let sizeMatches = expectedSize.map { size in
                frame.map { abs($0.width - size.width) < 2 && abs($0.height - size.height) < 2 } ?? false
            } ?? true
            if frame == nil { stability = NestedRdpWindowStability() }
            let fits = expectedBounds.map { bounds in
                frame.map { abs($0.width - bounds.width) < 4 && abs($0.height - bounds.height) < 4
                    && abs($0.minX - bounds.minX) < 4 && abs($0.minY - bounds.minY) < 4 } ?? false
            } ?? true
            if let rect = frame, stability.observe(x: rect.minX, y: rect.minY,
                width: fits && sizeMatches ? rect.width : 0, height: rect.height, fullscreen: isFullScreen(window),
                expectedFullscreen: fullscreen, nowNs: now) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { done(true) }
            } else if now >= deadline { done(false) }
            else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { poll() } }
        }
        poll()
    }
}
