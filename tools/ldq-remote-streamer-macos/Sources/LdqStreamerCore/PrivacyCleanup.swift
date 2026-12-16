import Foundation

/// A queued display-change callback must not recreate a curtain after session cleanup.
public final class PrivacyCurtainLifecycle: @unchecked Sendable {
    private let lock = NSLock()
    private var generation: UInt64 = 0
    private var finished = false
    public init() {}

    public func request() -> UInt64? {
        lock.lock(); defer { lock.unlock() }
        guard !finished else { return nil }
        generation &+= 1
        return generation
    }

    public func isCurrent(_ value: UInt64) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return !finished && generation == value
    }

    public func invalidate(permanently: Bool = false) {
        lock.lock(); defer { lock.unlock() }
        generation &+= 1
        finished = finished || permanently
    }
}

/// The owning session serializes calls. Restore normal blending before releasing
/// the reservation; if a token expired, retry with a fresh reservation. Retain
/// failed cleanup state so the final teardown/deinit can try again.
public final class PrivacyDisplayFade {
    public typealias Token = UInt32
    private let acquire: () -> Token?
    private let fade: (Token, Double, Double) -> Bool
    private let release: (Token) -> Bool
    private var token: Token?
    private var needsRestore = false
    private var engaged = false

    public init(acquire: @escaping () -> Token?, fade: @escaping (Token, Double, Double) -> Bool,
                release: @escaping (Token) -> Bool) {
        self.acquire = acquire; self.fade = fade; self.release = release
    }

    public func begin() -> Bool {
        if token != nil { return engaged }
        guard let reserved = acquire() else { return false }
        token = reserved
        needsRestore = true
        engaged = fade(reserved, 0, 1)
        return engaged
    }

    @discardableResult public func restore() -> Bool {
        guard needsRestore else { return true }
        engaged = false
        if let reserved = token {
            let restored = fade(reserved, 1, 0)
            let released = release(reserved)
            token = nil
            // The OS also unfades on a successful release. Either success restores visibility.
            if restored || released { needsRestore = false; return true }
        }
        guard let replacement = acquire() else { return false }
        token = replacement
        let restored = fade(replacement, 1, 0)
        let released = release(replacement)
        token = nil
        if restored || released { needsRestore = false; return true }
        return false
    }
}
