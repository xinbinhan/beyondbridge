/// Presentation state only. It never changes GUI agents or tears down a connection.
public struct AutomaticUnlockTransition {
    public private(set) var isPending = false
    public private(set) var requiresManualInput = false
    private var deadlineNs: UInt64 = 0

    public init() {}

    public mutating func begin(nowNs: UInt64, passwordBytes: Int, loginWindow: Bool) {
        requiresManualInput = loginWindow
        isPending = !loginWindow && passwordBytes > 0
        let seconds = UInt64(12 + min(max(passwordBytes, 0), 512) / 20)
        deadlineNs = isPending ? nowNs &+ seconds * 1_000_000_000 : 0
    }

    @discardableResult
    public mutating func finish(success: Bool) -> Bool {
        guard isPending else { return false }
        isPending = false
        requiresManualInput = !success
        deadlineNs = 0
        return true
    }

    @discardableResult
    public mutating func expire(nowNs: UInt64) -> Bool {
        guard isPending, nowNs >= deadlineNs else { return false }
        return finish(success: false)
    }
}
