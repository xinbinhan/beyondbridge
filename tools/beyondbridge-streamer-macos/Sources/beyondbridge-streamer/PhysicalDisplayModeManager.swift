import CoreGraphics
import ApplicationServices
import Foundation
import BeyondBridgeStreamerCore

/// Owns only session-scoped physical display overrides. No persistent system preferences are written.
final class PhysicalDisplayModeManager {
    private struct Saved {
        let mode: CGDisplayMode
        let identity: String
    }
    private var originals: [CGDirectDisplayID: Saved] = [:]
    private var originalOrigins: [CGDirectDisplayID: (point: CGPoint, identity: String)] = [:]
    private let privacyFade = PrivacyDisplayFade(
        acquire: {
            var token: CGDisplayFadeReservationToken = 0
            let result = CGAcquireDisplayFadeReservation(15, &token)
            guard result == .success else {
                fputs("[privacy-cleanup] fade reservation failed: \(result.rawValue)\n", stderr)
                return nil
            }
            return token
        },
        fade: { token, from, to in
            let result = CGDisplayFade(token, 0, CGDisplayBlendFraction(from), CGDisplayBlendFraction(to), 0, 0, 0, 1)
            if result != .success { fputs("[privacy-cleanup] fade \(from)->\(to) failed: \(result.rawValue)\n", stderr) }
            return result == .success
        },
        release: { token in
            let result = CGReleaseDisplayFadeReservation(token)
            if result != .success { fputs("[privacy-cleanup] fade release failed: \(result.rawValue)\n", stderr) }
            return result == .success
        }
    )

    private func identity(_ id: CGDirectDisplayID) -> String {
        CGDisplayCreateUUIDFromDisplayID(id).map {
            CFUUIDCreateString(nil, $0.takeRetainedValue()) as String
        } ?? "\(id):\(CGDisplayVendorNumber(id)):\(CGDisplayModelNumber(id)):\(CGDisplaySerialNumber(id))"
    }

    private func spec(_ mode: CGDisplayMode, displayID: CGDirectDisplayID) -> PhysicalDisplayMode {
        let rotated = Int(CGDisplayRotation(displayID).rounded()) % 180 != 0
        return PhysicalDisplayMode(id: mode.ioDisplayModeID,
            width: rotated ? mode.height : mode.width, height: rotated ? mode.width : mode.height,
            pixelWidth: rotated ? mode.pixelHeight : mode.pixelWidth,
            pixelHeight: rotated ? mode.pixelWidth : mode.pixelHeight, refreshRate: mode.refreshRate)
    }

    private func error(_ text: String) -> NSError {
        NSError(domain: "BBPhysicalDisplay", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
    }

    private func sameDesktop(_ a: CGDisplayMode, _ b: CGDisplayMode) -> Bool {
        a.width == b.width && a.height == b.height && a.pixelWidth == b.pixelWidth && a.pixelHeight == b.pixelHeight
    }

    private func beginPrivacyTransition(_ curtain: PrivacyCurtainController?) throws {
        guard let curtain else { return }
        guard curtain.waitForPhysicalCoverage() else { throw error("实体屏隐私遮罩未就绪，取消分辨率调整") }
        guard privacyFade.begin() else {
            throw error("无法启用隐私屏过渡保护，取消分辨率调整")
        }
    }

    private func finishPrivacyTransition(_ curtain: PrivacyCurtainController?) throws {
        if let curtain {
            var covered = false
            for _ in 0..<40 {
                if curtain.refreshPhysicalAndVerifyCoverage() { covered = true; break }
                Thread.sleep(forTimeInterval: 0.05)
            }
            guard covered else { throw error("调整分辨率后无法确认隐私遮罩，停止采集") }
        }
        releasePrivacyTransition()
    }

    /// Called only after capture stopped. Keeps a failed transition black until session cleanup.
    func apply(displayID: CGDirectDisplayID, requestedWidth: Int, requestedHeight: Int,
               scalePercent: Int, privacyCurtain: PrivacyCurtainController?) throws {
        guard CGDisplayIsOnline(displayID) != 0, CGDisplayIsInMirrorSet(displayID) == 0,
              let current = CGDisplayCopyDisplayMode(displayID) else {
            throw error("当前实体显示器不可调整或处于镜像组；未更改显示模式")
        }
        let baseline = originals[displayID]?.mode ?? current
        let options = [kCGDisplayShowDuplicateLowResolutionModes as String: true] as CFDictionary
        let modes = (CGDisplayCopyAllDisplayModes(displayID, options) as? [CGDisplayMode] ?? [])
            .filter { $0.isUsableForDesktopGUI() }
        guard let selected = PhysicalDisplayModePolicy.select(
            modes: modes.map { spec($0, displayID: displayID) },
            requestedWidth: requestedWidth, requestedHeight: requestedHeight,
            scalePercent: scalePercent, original: spec(baseline, displayID: displayID)),
              let target = modes.first(where: { spec($0, displayID: displayID) == selected }) else {
            throw error("该实体屏没有可用的桌面显示模式")
        }
        let previousDisplays = originals.keys.filter { $0 != displayID }
        let changeCurrent = !sameDesktop(current, target)
        guard changeCurrent || !previousDisplays.isEmpty else { return }
        try beginPrivacyTransition(privacyCurtain)
        for id in MacVirtualDisplayManager.activePhysicalDisplayIDs() where originalOrigins[id] == nil {
            originalOrigins[id] = (CGDisplayBounds(id).origin, identity(id))
        }
        // Return the screen we left to its native layout before resizing the selected screen.
        for id in previousDisplays { try restore(id) }
        if changeCurrent {
            if originals[displayID] == nil { originals[displayID] = Saved(mode: current, identity: identity(displayID)) }
            let result = CGDisplaySetDisplayMode(displayID, target, nil)
            guard result == .success else { throw error("设置实体屏模式失败: \(result.rawValue)") }
            guard let applied = CGDisplayCopyDisplayMode(displayID), sameDesktop(applied, target) else {
                throw error("系统未应用请求的实体屏模式")
            }
        }
        try finishPrivacyTransition(privacyCurtain)
        fputs("[display-mode] display=\(displayID) requested=\(requestedWidth)x\(requestedHeight) scale=\(scalePercent)% logical=\(selected.width)x\(selected.height) backing=\(selected.pixelWidth)x\(selected.pixelHeight) supported-mode=\(selected.id)\n", stdout)
        fflush(stdout)
    }

    private func restore(_ id: CGDirectDisplayID) throws {
        guard let saved = originals[id] else { return }
        guard CGDisplayIsOnline(id) != 0, identity(id) == saved.identity else {
            originals.removeValue(forKey: id)
            return
        }
        let result = CGDisplaySetDisplayMode(id, saved.mode, nil)
        guard result == .success else { throw error("恢复实体屏 \(id) 模式失败: \(result.rawValue)") }
        guard let current = CGDisplayCopyDisplayMode(id), sameDesktop(current, saved.mode) else {
            throw error("系统未恢复实体屏 \(id) 的原始桌面尺寸")
        }
        originals.removeValue(forKey: id)
    }

    func restoreAll(privacyCurtain: PrivacyCurtainController?) {
        if !originals.isEmpty {
            do {
                try beginPrivacyTransition(privacyCurtain)
                for id in Array(originals.keys) { try restore(id) }
            } catch {
                // Restoring the desktop is still required if the fade hardware is unavailable.
                fputs("[display-mode] restore warning: \(error.localizedDescription)\n", stderr)
                for id in Array(originals.keys) { try? restore(id) }
            }
        }
        if !originalOrigins.isEmpty {
            var config: CGDisplayConfigRef?
            if CGBeginDisplayConfiguration(&config) == .success, let config {
                for (id, origin) in originalOrigins where CGDisplayIsOnline(id) != 0 && identity(id) == origin.identity {
                    CGConfigureDisplayOrigin(config, id, Int32(origin.point.x.rounded()), Int32(origin.point.y.rounded()))
                }
                CGCompleteDisplayConfiguration(config, .forSession)
            }
            originalOrigins.removeAll()
        }
        _ = privacyCurtain?.refreshPhysicalAndVerifyCoverage()
        // Caller removes curtains only after all original modes/origins have been restored,
        // and releases the transition black-out last.
    }

    func releasePrivacyTransition() {
        if !privacyFade.restore() {
            fputs("[privacy-cleanup] could not restore normal display blend; will retry at final teardown\n", stderr)
            fflush(stderr)
        }
    }

    deinit { releasePrivacyTransition() }
}
