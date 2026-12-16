import Foundation

public enum SessionDisconnectPolicy {
    public static func shouldLock(explicitLock: Bool, lockOnDisconnect: Bool, extend: Bool,
                                  extendDisconnect: Bool, loginWindow: Bool, serviceStopping: Bool) -> Bool {
        guard !extend && !extendDisconnect else { return false }
        if explicitLock { return true }
        // The old login-window worker or a locally replaced worker must not lock the
        // newly unlocked Aqua session during an internal host/session hand-off.
        return lockOnDisconnect && !loginWindow && !serviceStopping
    }
}
