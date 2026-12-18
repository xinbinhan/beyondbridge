import ApplicationServices
import Foundation
import BeyondBridgeStreamerCore

/// Observe hardware activity without consuming keys used to unlock the local Mac.
final class LocalDesktopTakeover {
    private let lock = NSLock()
    private var requested = false
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    func observe(_ event: CGEvent) {
        guard event.getIntegerValueField(.eventSourceUnixProcessID) == 0,
              !VirtualDisplayMath.isInjectedEventTag(event.getIntegerValueField(.eventSourceUserData)) else { return }
        lock.lock(); requested = true; lock.unlock()
    }
    func reset() { lock.lock(); requested = false; lock.unlock() }
    var shouldRestore: Bool {
        lock.lock(); let value = requested; lock.unlock()
        return value && !SessionState.current().isLockedOrPreLogin
    }
    func start() {
        DispatchQueue.main.async { [self] in
            let mask = [CGEventType.keyDown, .mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel]
                .reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
            tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .tailAppendEventTap,
                options: .listenOnly, eventsOfInterest: mask, callback: { _, type, event, refcon in
                    guard let refcon else { return Unmanaged.passUnretained(event) }
                    let monitor = Unmanaged<LocalDesktopTakeover>.fromOpaque(refcon).takeUnretainedValue()
                    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                        if let tap = monitor.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                    } else if event.getIntegerValueField(.eventSourceUnixProcessID) == 0 &&
                        !VirtualDisplayMath.isInjectedEventTag(event.getIntegerValueField(.eventSourceUserData)) {
                        monitor.lock.lock(); monitor.requested = true; monitor.lock.unlock()
                    }
                    return Unmanaged.passUnretained(event)
                }, userInfo: Unmanaged.passUnretained(self).toOpaque())
            if let tap {
                source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
                CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
                CGEvent.tapEnable(tap: tap, enable: true)
            } else {
                fputs("[desktop-retention] local input monitor unavailable; retention disabled\n", stderr)
            }
        }
    }
    var available: Bool {
        if Thread.isMainThread { return tap != nil }
        return DispatchQueue.main.sync { self.tap != nil }
    }
    func stop() {
        let work = {
            if let tap = self.tap { CFMachPortInvalidate(tap) }
            if let source = self.source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
            self.tap = nil; self.source = nil
        }
        if Thread.isMainThread { work() } else { DispatchQueue.main.sync(execute: work) }
    }
}
