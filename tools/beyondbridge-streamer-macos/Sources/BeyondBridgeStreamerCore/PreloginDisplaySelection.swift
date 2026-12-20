/// One-session recovery policy: never retry a failed pre-login virtual display in a loop.
public enum PreloginDisplaySelection: Equatable {
    case adaptive
    case physical

    public func deferVirtual(loginWindow: Bool, locked: Bool, hasPhysical: Bool, extendDisplay: Bool = false, legacyLoginWindow: Bool = false) -> Bool {
        guard locked && hasPhysical else { return false }
        return !loginWindow || legacyLoginWindow || extendDisplay || self == .physical
    }

    @discardableResult
    public mutating func recoverToPhysical(hasPhysical: Bool) -> Bool {
        guard hasPhysical, self == .adaptive else { return false }
        self = .physical
        return true
    }

    public mutating func toggle() { self = self == .adaptive ? .physical : .adaptive }
}
