import ScreenCaptureKit
import CoreGraphics
import CoreMedia
import Darwin
import Foundation
import BeyondBridgeStreamerCore

private final class MonotonicVideoSeqCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value: UInt32 = 0

    func next() -> UInt32 {
        lock.lock()
        value &+= 1
        if value == 0 {
            value = 1
        }
        let v = value
        lock.unlock()
        return v
    }
}

private final class ActiveSessionContext {
    let lock = NSLock()
    let sendLock = NSLock()
    let videoSeqCounter = MonotonicVideoSeqCounter()
    var videoStartupRecovery = VideoStartupRecovery()
    var cfg: StreamSessionConfig
    var usedPrivacyScreen: Bool
    var stopSession = false
    private var didTeardown = false
    var configDirty = false
    var captureChanging = false
    var forceIDR = true
    var bitrateDirty = false
    var inputBlockDirty = false
    var paceDelayMs = 0
    var explicitDisconnectLock = false
    var explicitExtendDisconnect = false

    var capturer: VideoCaptureSource?
    var encoder: VideoEncoder?
    var audioEncoder: AudioStreamEncoder?
    var activeGeometry: DisplayGeometryInfo?
    var selectedPhysicalDisplayID: CGDirectDisplayID?
    var pickerCaptureDisplayID: CGDirectDisplayID?
    var pendingScreenSelection: ScreenPickerRequest?
    var screenSelectionInFlight = false
    var preloginDisplay = PreloginDisplaySelection.adaptive
    var captureStartedAtNs: UInt64 = 0
    var switchPhysicalDisplayRequested = false
    var switchSpaceAfterCapture = false
    var firstSpaceAfterCapture = false
    var startedLockedOrPreLogin = false
    var startedWithFallbackCanvas = false
    var unlockTransition = AutomaticUnlockTransition()
    var automaticUnlockPending: Bool { unlockTransition.isPending }
    var automaticUnlockFailed: Bool { unlockTransition.requiresManualInput }
    var lastCursorRefHeightPx: UInt16 = 0
    var lastHostScalePercent: UInt16 = 0
    let vddManager: MacVirtualDisplayManager
    var preserveDesktop = false
    var localTakeover: (() -> Bool)?
    var restoringLocally = false
    let physicalCurtain = PrivacyCurtainController()
    let physicalModes = PhysicalDisplayModeManager()

    init(cfg: StreamSessionConfig, vddManager: MacVirtualDisplayManager) {
        self.vddManager = vddManager
        self.cfg = cfg
        self.usedPrivacyScreen = cfg.privacyScreen
    }

    func shouldStop(globalShutdown: () -> Bool) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if localTakeover?() == true { restoringLocally = true; return true }
        return stopSession || globalShutdown()
    }

    func requestStop(lockOnDisconnectExplicit: Bool = false, extendDisconnectExplicit: Bool = false) {
        lock.lock()
        if lockOnDisconnectExplicit {
            explicitDisconnectLock = true
        }
        if extendDisconnectExplicit {
            explicitExtendDisconnect = true
        }
        stopSession = true
        lock.unlock()
    }

    func teardownMedia() {
        lock.lock()
        let cap = capturer
        let enc = encoder
        let aEnc = audioEncoder
        capturer = nil
        encoder = nil
        audioEncoder = nil
        activeGeometry = nil
        lock.unlock()

        cap?.stop()
        enc?.close()
        aEnc?.close()
    }

    func teardownAll() {
        lock.lock()
        if didTeardown { lock.unlock(); return }
        didTeardown = true
        stopSession = true
        lock.unlock()
        teardownMedia()
        lock.lock()
        let privacy = cfg.privacyScreen
        lock.unlock()
        physicalModes.restoreAll(privacyCurtain: privacy ? physicalCurtain : nil)
        if preserveDesktop && !restoringLocally { vddManager.suspendForReconnect() }
        else { vddManager.deactivate(permanently: true) }
        physicalCurtain.close(permanently: true)
        physicalModes.releasePrivacyTransition()
        fputs("[privacy-cleanup] session teardown completed\n", stderr)
        fflush(stderr)
    }
}

final class StreamServerRuntime {
    private var recycleAfterPrivacySession = false
    private var retainedDesktop = false
    private var desktopManager = MacVirtualDisplayManager()
    private let localDesktop = LocalDesktopTakeover()
    private let listenAddr: String
    private let requiredAuthToken: String?
    private let sessionMode: StreamSessionMode
    private let loginUser: String?
    private let shutdownFlag: () -> Bool

    init(
        listenAddr: String,
        requiredAuthToken: String?,
        sessionMode: StreamSessionMode = .aqua,
        loginUser: String? = nil,
        shutdownFlag: @escaping () -> Bool
    ) {
        self.listenAddr = listenAddr
        self.requiredAuthToken = requiredAuthToken
        self.sessionMode = sessionMode
        let cleanUser = (loginUser ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        self.loginUser = cleanUser.isEmpty ? nil : cleanUser
        self.shutdownFlag = shutdownFlag
    }

    func run() throws {
        let listenerFD = try SocketIO.createTCPListener(address: listenAddr)
        defer { Darwin.close(listenerFD) }

        // Recover stale crash backups only after this single-instance listener owns the port,
        // preventing accidental invocations from resetting an active session's virtual display.
        _ = MacVirtualDisplayManager.restoreBackupIfPresent()
        _ = HostAudioMuteGuard.restoreBackupIfPresent()

        fputs("[main] listening on \(listenAddr)\n", stdout)
        fflush(stdout)

        localDesktop.start()
        defer { localDesktop.stop(); desktopManager.deactivate(permanently: true) }
        while !shutdownFlag() {
            desktopManager.resumePendingFullscreen()
            if retainedDesktop && localDesktop.shouldRestore {
                desktopManager.deactivate(permanently: true)
                desktopManager = MacVirtualDisplayManager()
                retainedDesktop = false
                localDesktop.reset()
                fputs("[desktop-retention] restored original layout for local user\n", stderr)
            }
            guard let clientFD = SocketIO.acceptClient(listenerFD: listenerFD, timeoutMs: 250) else {
                continue
            }
            handleClient(clientFD: clientFD)
            if (recycleAfterPrivacySession && !retainedDesktop) || ScreenCapturer.requiresProcessRecycle {
                fputs("[privacy-cleanup] exiting cleaned-up helper: usedPrivacy=\(recycleAfterPrivacySession) captureStopUncertain=\(ScreenCapturer.requiresProcessRecycle); releasing remaining WindowServer resources\n", stderr)
                fflush(stderr)
                return
            }
        }
    }

    private func verifyClientAuth(fd: Int32) -> Bool {
        guard let token = requiredAuthToken, !token.isEmpty else {
            return true
        }
        let deadlineNs = DispatchTime.now().uptimeNanoseconds + 1_500_000_000
        while !shutdownFlag() {
            let nowNs = DispatchTime.now().uptimeNanoseconds
            if nowNs >= deadlineNs {
                return false
            }
            let remMs = Int32(min(250, max(1, (deadlineNs - nowNs) / 1_000_000)))
            if !SocketIO.waitReadable(fd: fd, timeoutMs: remMs) {
                continue
            }
            guard let hdr = SocketIO.recvExact(fd: fd, count: 5) else {
                return false
            }
            let msgLen = Int(readUInt32BE(hdr, offset: 0))
            let msgType = hdr[4]
            guard msgType == MsgType.auth.rawValue, msgLen >= 33, msgLen <= 256 else {
                return false
            }
            guard let payload = SocketIO.recvExact(fd: fd, count: msgLen - 1) else {
                return false
            }
            return AuthHelper.constantTimeEquals(payload, Data(token.utf8))
        }
        return false
    }

    private func handleClient(clientFD: Int32) {
        defer { Darwin.close(clientFD) }
        if !verifyClientAuth(fd: clientFD) {
            fputs("[auth] rejected unauthenticated local client\n", stderr)
            fflush(stderr)
            return
        }
        fputs("[main] client connected\n", stdout)
        fflush(stdout)

        var initialCfg = StreamSessionConfig()
        var pendingUnlockPw: Data?

        // Drain initial MSG_HELLO / MSG_SET_VIDEO_CONFIG / MSG_UNLOCK_SESSION (wait up to 800ms for first packet, 30ms thereafter).
        for idx in 0..<8 {
            if !SocketIO.waitReadable(fd: clientFD, timeoutMs: idx == 0 ? 800 : 30) {
                break
            }
            guard let hdr = SocketIO.recvExact(fd: clientFD, count: 5) else {
                return
            }
            let msgLen = Int(readUInt32BE(hdr, offset: 0))
            guard msgLen >= 1 && msgLen <= 4096 else { break }
            let bodyLen = msgLen - 1
            guard let body = SocketIO.recvExact(fd: clientFD, count: bodyLen) else {
                return
            }
            let msgType = hdr[4]
            if msgType == MsgType.hello.rawValue || msgType == MsgType.setVideoConfig.rawValue {
                _ = initialCfg.applyVideoConfigPayload(body)
            } else if msgType == MsgType.unlockSession.rawValue, !body.isEmpty {
                pendingUnlockPw = body
            } else if msgType == MsgType.specialAction.rawValue, let act = body.first, act == SpecialAction.disconnectLock {
                InputInjector().lockMacScreen()
                return
            } else if msgType == MsgType.specialAction.rawValue, let act = body.first, act == SpecialAction.extendDisconnect {
                return
            }
        }

        if SocketIO.isClosedNonBlocking(fd: clientFD) || shutdownFlag() {
            return
        }

        if retainedDesktop && initialCfg.extendDisplay {
            desktopManager.deactivate(permanently: true)
            desktopManager = MacVirtualDisplayManager()
            retainedDesktop = false
            localDesktop.reset()
        }
        let input = InputInjector()
        input.ensureAccessibilityWarningLogged()
        let powerGuard = DisplayPowerGuard()
        powerGuard.beginKeepAwake()
        defer { powerGuard.endKeepAwake() }
        let audioMuteGuard = HostAudioMuteGuard()
        defer { audioMuteGuard.restoreAll() }
        let unlockManager = UnlockManager()
        defer { unlockManager.cancel() }
        let clipboard = ClipboardSync()
        let cursor = CursorTracker()
        let caretProbe = CaretProbeSession()
        defer { caretProbe.stop() }
        if !retainedDesktop { localDesktop.reset() }
        let state = ActiveSessionContext(cfg: initialCfg, vddManager: desktopManager)
        // A short-lived authenticated reconnect may fail before the media loop.
        // It must inherit the previous desktop instead of tearing it down by default.
        state.preserveDesktop = retainedDesktop
        state.localTakeover = { [self] in localDesktop.shouldRestore }
        state.vddManager.inputGuard.onPhysicalActivity = { [weak localDesktop] event in
            localDesktop?.observe(event)
        }
        defer {
            state.teardownAll()
            state.lock.lock()
            let usedPrivacy = state.usedPrivacyScreen
            state.lock.unlock()
            if usedPrivacy { recycleAfterPrivacySession = true }
            retainedDesktop = state.preserveDesktop && !state.restoringLocally
            if !retainedDesktop { desktopManager = MacVirtualDisplayManager() }
        }
        state.unlockTransition.begin(nowNs: DispatchTime.now().uptimeNanoseconds,
            passwordBytes: pendingUnlockPw?.count ?? 0, loginWindow: sessionMode == .loginWindow)
        if sessionMode == .loginWindow {
            // Cold-boot login must remain manually operable. Do not mask it or inject
            // saved credentials while the login UI / recording permission is unavailable.
            pendingUnlockPw = nil
            fputs("[auth] first login: manual input enabled; automatic transition skipped\n", stderr)
            fflush(stderr)
        }
        let unlockFinished: (Bool) -> Void = { [weak state] success in
            guard let state else { return }
            state.lock.lock()
            defer { state.lock.unlock() }
            guard !state.stopSession, state.unlockTransition.finish(success: success) else { return }
            if state.startedWithFallbackCanvas && state.startedLockedOrPreLogin {
                state.configDirty = true
            }
        }
        state.vddManager.sessionEmergencyHandler = { [weak state] in
            state?.physicalCurtain.close()
            state?.vddManager.inputGuard.stop()
            state?.requestStop()
        }
        let spaceSwitcher = SpaceSwitcher(input: input, refreshFullscreen: { [weak state] id in
            guard let state else { return }
            state.lock.lock()
            let allowed = !state.stopSession && !state.cfg.extendDisplay && !state.captureChanging &&
                state.activeGeometry?.displayID == id
            state.lock.unlock()
            guard allowed else { return }
            state.vddManager.refreshAfterSpaceChange(id)
            state.lock.lock(); state.forceIDR = true; state.lock.unlock()
        }) { target in
            state.lock.lock()
            if !state.cfg.extendDisplay && !state.stopSession {
                state.selectedPhysicalDisplayID = target
                state.pickerCaptureDisplayID = target
                state.cfg.useVirtualDisplay = state.cfg.privacyScreen
                state.switchPhysicalDisplayRequested = false
                state.switchSpaceAfterCapture = false
                state.firstSpaceAfterCapture = true
                state.configDirty = true
                state.forceIDR = true
            }
            state.lock.unlock()
        }
        defer { spaceSwitcher.cancel() }

        let sendPacket: (_ type: UInt8, _ payload: Data) -> Bool = { type, payload in
            let framed = StreamProtocol.encodePacket(type: type, payload: payload)
            state.sendLock.lock()
            defer { state.sendLock.unlock() }
            return SocketIO.sendExact(fd: clientFD, data: framed)
        }
        let screenPicker = ScreenPickerCatalog()
        defer { screenPicker.cancel() }
        let sendPicker: (Data) -> Void = { data in
            if !state.shouldStop(globalShutdown: self.shutdownFlag) {
                _ = sendPacket(MsgType.screenPickerResult.rawValue, data)
            }
        }
        func finishScreenSelection(_ request: ScreenPickerRequest, _ geometry: DisplayGeometryInfo) {
            guard request.displayId == geometry.displayID, CGDisplayIsActive(geometry.displayID) != 0 else {
                state.lock.lock(); state.screenSelectionInFlight = false; state.lock.unlock()
                sendPicker(ScreenPickerCatalog.response(requestId: request.requestId, error: "目标显示器已变化，请刷新后重试"))
                return
            }
            spaceSwitcher.select(spaceID: UInt64(request.spaceId ?? "0") ?? 0, geometry: geometry) { success in
                state.lock.lock(); state.screenSelectionInFlight = false; state.lock.unlock()
                sendPicker(ScreenPickerCatalog.response(requestId: request.requestId,
                    error: success ? nil : "桌面已变化或系统未确认切换，请刷新后重试", selected: success))
            }
        }

        func startMedia(_ curCfg: StreamSessionConfig) -> Bool {
            state.lock.lock()
            state.captureChanging = true
            let encoderGeneration = state.videoStartupRecovery.begin(nowNs: DispatchTime.now().uptimeNanoseconds)
            let automaticUnlockPending = state.automaticUnlockPending
            let automaticUnlockFailed = state.automaticUnlockFailed
            let preloginDisplay = state.preloginDisplay
            let advanceDisplay = state.switchPhysicalDisplayRequested
            let previousDisplayID = advanceDisplay ? state.activeGeometry?.displayID : state.selectedPhysicalDisplayID
            let pickerPhysical = state.pickerCaptureDisplayID.flatMap { id -> CGDirectDisplayID? in
                CGDisplayIsActive(id) != 0 && CGDisplayVendorNumber(id) != DisplayTopologyPolicy.virtualVendorID ? id : nil
            }
            state.switchPhysicalDisplayRequested = false
            state.lock.unlock()
            defer { state.lock.lock(); state.captureChanging = false; state.lock.unlock() }
            state.teardownMedia()
            let sessSnap = SessionState.current(mode: self.sessionMode)
            let lockedOrPreLogin = sessSnap.isLockedOrPreLogin
            let wantAudioMute = curCfg.redirectAudio && self.sessionMode != .loginWindow && !lockedOrPreLogin
            if !wantAudioMute {
                audioMuteGuard.setMutedForRemote(false)
            }
            DisplayPowerGuard.wakeDisplay()

            do {
                let currentVirtualID = state.vddManager.currentDisplayID
                let physDisplays = MacVirtualDisplayManager.activePhysicalDisplayIDs(excluding: currentVirtualID)
                let headlessFallback = physDisplays.isEmpty && !curCfg.useVirtualDisplay && !curCfg.extendDisplay
                let legacyLoginWindow: Bool
                if #available(macOS 14.0, *) { legacyLoginWindow = false }
                else { legacyLoginWindow = self.sessionMode == .loginWindow }
                let deferVirtualForLock = preloginDisplay.deferVirtual(loginWindow: self.sessionMode == .loginWindow,
                    locked: lockedOrPreLogin, hasPhysical: !physDisplays.isEmpty, extendDisplay: curCfg.extendDisplay,
                    legacyLoginWindow: legacyLoginWindow)
                if legacyLoginWindow && deferVirtualForLock {
                    fputs("[login-display] macOS 13 LoginWindow: using physical login screen before user login\n", stderr)
                }
                if self.sessionMode != .loginWindow && !lockedOrPreLogin && !CGPreflightScreenCaptureAccess() {
                    fputs("[session] failed to start macOS capture/encode: 未授予屏幕录制 TCC 权限，请在 系统设置 -> 隐私与安全性 -> 录屏与系统录音 中开启 BB远控\n", stderr)
                    fflush(stderr)
                    return false
                }
                var wantVirtual = !deferVirtualForLock && MacScreenCyclePolicy.wantsVirtualCapture(
                    useVirtual: curCfg.useVirtualDisplay, privacy: curCfg.privacyScreen,
                    extend: curCfg.extendDisplay, hasPhysical: !physDisplays.isEmpty)
                if pickerPhysical != nil && !lockedOrPreLogin && !curCfg.extendDisplay { wantVirtual = false }
                let physicalPrivacy = curCfg.privacyScreen && !curCfg.extendDisplay && !physDisplays.isEmpty
                    && !lockedOrPreLogin && self.sessionMode != .loginWindow
                if physicalPrivacy { state.physicalCurtain.updatePhysical(enabled: true, excludingDisplayID: currentVirtualID) }
                if !physicalPrivacy { state.physicalCurtain.updatePhysical(enabled: false) }

                var targetDisplayID: CGDirectDisplayID?
                var exactStreamW: Int?
                var exactStreamH: Int?
                var expectedLogicalW: Int?
                var expectedLogicalH: Int?

                if wantVirtual {
                    // Stage virtual display topology & window migration first; engage black privacy
                    // curtains / local input locks only after SCStream startCapture succeeds.
                    if let activated = state.vddManager.activateOrReconfigure(
                        requestedW: curCfg.requestedWidth,
                        requestedH: curCfg.requestedHeight,
                        fps: curCfg.fps,
                        scalePercent: curCfg.streamScalePercent,
                        extendDisplay: curCfg.extendDisplay,
                        extendPlacement: curCfg.extendPlacement,
                        privacyScreen: false,
                        headlessFallback: headlessFallback,
                        blockHostInput: self.sessionMode != .loginWindow && (physicalPrivacy || curCfg.blockHostInput),
                        manageWindows: self.sessionMode != .loginWindow
                    ) {
                        targetDisplayID = activated.displayID
                        exactStreamW = activated.spec.streamWidth
                        exactStreamH = activated.spec.streamHeight
                        expectedLogicalW = activated.spec.logicalWidth
                        expectedLogicalH = activated.spec.logicalHeight
                    } else if self.sessionMode == .loginWindow && !physDisplays.isEmpty {
                        state.lock.lock()
                        state.preloginDisplay.recoverToPhysical(hasPhysical: true)
                        state.lock.unlock()
                        wantVirtual = false
                        fputs("[login-display] virtual display unavailable; recovering physical login screen\n", stderr)
                        fflush(stderr)
                    } else {
                        fputs("[session] failed to activate macOS virtual display\n", stderr)
                        fflush(stderr)
                        return false
                    }
                }
                if !wantVirtual {
                    // With physical privacy active, an inactive VDD must not stop the shared
                    // input guard during capture reinitialization or display-mode changes.
                    let keepDesktopForUnlock = RemoteDesktopRetentionPolicy.keepDisplayDuringUnlock(
                        aqua: self.sessionMode == .aqua, locked: lockedOrPreLogin,
                        displayID: currentVirtualID, extended: curCfg.extendDisplay)
                    if keepDesktopForUnlock {
                        fputs("[desktop-retention] retaining display during physical unlock capture id=\(currentVirtualID)\n", stderr)
                    } else if pickerPhysical == nil && (!physicalPrivacy || currentVirtualID != 0) {
                        state.vddManager.deactivate()
                    }
                    let physicalIDs = MacVirtualDisplayManager.activePhysicalDisplayIDs()
                    targetDisplayID = pickerPhysical ?? DisplayMath.resolvePhysicalDisplay(
                        displayIDs: physicalIDs, currentID: previousDisplayID,
                        mainID: CGMainDisplayID(), advance: advanceDisplay
                    )
                    state.lock.lock()
                    state.selectedPhysicalDisplayID = targetDisplayID
                    state.lock.unlock()
                    if advanceDisplay, let targetDisplayID {
                        fputs("[session] switching physical display to \(targetDisplayID)\n", stderr)
                    }
                    state.vddManager.inputGuard.configure(
                        blockLocalInput: !lockedOrPreLogin && (curCfg.blockHostInput || physicalPrivacy),
                        confineToVirtualBoundsPts: physicalPrivacy ? targetDisplayID.map { CGDisplayBounds($0) } : nil,
                        onEmergencyPanic: { [weak state] in
                            state?.physicalCurtain.close()
                            state?.vddManager.inputGuard.stop()
                            state?.requestStop()
                        }
                    )
                }

                let startFallbackCanvas: (_ reason: String) -> Bool = { reason in
                    audioMuteGuard.setMutedForRemote(false)
                    fputs("[session] ⚠️ \(reason); starting login wait canvas stream so auto-unlock stays reachable\n", stderr)
                    fflush(stderr)
                    do {
                        let title = self.sessionMode == .loginWindow ? "请手动登录 Mac" : automaticUnlockPending ? "正在安全解锁 Mac"
                            : (automaticUnlockFailed ? "请手动解锁 Mac" : "macOS 正在等待登录")
                        let subtitle = automaticUnlockPending
                            ? "正在输入已保存的凭据，完成后自动进入适配当前屏幕的桌面。\n如自动解锁未成功，将恢复锁屏画面供手动操作。"
                            : "自动等待已关闭，远程键盘输入已开放。\n当前无法取得系统登录画面；请在 Mac 本机或可显示登录画面的工具中完成首次登录。"
                        var vidEncRef: VideoEncoder?
                        let fallbackCap = FallbackStatusCapturer(titleText: title, subtitleText: subtitle,
                            requestedWidth: curCfg.requestedWidth, requestedHeight: curCfg.requestedHeight) { pb, pts in
                            state.lock.lock()
                            let needIDR = state.forceIDR
                            if state.forceIDR { state.forceIDR = false }
                            state.lock.unlock()
                            vidEncRef?.encode(pixelBuffer: pb, pts: pts, forceKeyFrame: needIDR)
                        }
                        let geom = fallbackCap.geometry
                        let vidEnc = try VideoEncoder(
                            width: geom.streamWidth,
                            height: geom.streamHeight,
                            fps: 15,
                            bitrateBps: min(4_000_000, curCfg.effectiveBitrateBps),
                            preferHEVC: curCfg.preferHEVC,
                            seqAllocator: { state.videoSeqCounter.next() },
                            onEncodedFrame: { isIDR, isHEVC, ptsUs, seq, annexB in
                                state.lock.lock()
                                state.videoStartupRecovery.encodedFrame(generation: encoderGeneration)
                                state.lock.unlock()
                                let payload = StreamProtocol.encodeVideoFrame(
                                    isIDR: isIDR,
                                    isHEVC: isHEVC,
                                    ptsUs: ptsUs,
                                    seq: seq,
                                    annexBData: annexB
                                )
                                if !sendPacket(MsgType.videoFrame.rawValue, payload) {
                                    state.requestStop()
                                }
                            }
                        )
                        vidEncRef = vidEnc
                        let curMetrics = cursor.measureReferenceCursorMetrics(geometry: geom)
                        let videoInfo = StreamProtocol.encodeVideoInfo(
                            captureW: UInt16(geom.pixelWidth),
                            captureH: UInt16(geom.pixelHeight),
                            streamW: UInt16(geom.streamWidth),
                            streamH: UInt16(geom.streamHeight),
                            fps: 15,
                            isHEVC: curCfg.preferHEVC,
                            cursorRefHeightPx: curMetrics.refHeightPx,
                            hostScalePercent: curMetrics.scalePercent
                        )
                        guard sendPacket(MsgType.videoInfo.rawValue, videoInfo) else {
                            vidEnc.close()
                            return false
                        }
                        state.lock.lock()
                        state.videoStartupRecovery.captureStarting(generation: encoderGeneration,
                            nowNs: DispatchTime.now().uptimeNanoseconds)
                        state.captureStartedAtNs = DispatchTime.now().uptimeNanoseconds
                        state.lock.unlock()
                        try fallbackCap.start()

                        state.lock.lock()
                        state.activeGeometry = geom
                        state.lastCursorRefHeightPx = curMetrics.refHeightPx
                        state.lastHostScalePercent = curMetrics.scalePercent
                        state.encoder = vidEnc
                        state.audioEncoder = nil
                        state.capturer = fallbackCap
                        state.startedLockedOrPreLogin = lockedOrPreLogin
                        state.startedWithFallbackCanvas = true
                        state.lock.unlock()
                        return true
                    } catch {
                        fputs("[session] failed to start fallback canvas: \(error.localizedDescription)\n", stderr)
                        fflush(stderr)
                        return false
                    }
                }

                if lockedOrPreLogin && automaticUnlockPending {
                    return startFallbackCanvas("auto-unlock transition")
                }

                if physicalPrivacy {
                    state.physicalCurtain.updatePhysical(enabled: true, excludingDisplayID: wantVirtual ? (targetDisplayID ?? 0) : 0)
                    guard state.physicalCurtain.waitForPhysicalCoverage() else {
                        throw NSError(domain: "BBPrivacyCapture", code: 4,
                            userInfo: [NSLocalizedDescriptionKey: "隐私遮罩未就绪，未开始传输桌面"])
                    }
                    let bounds = targetDisplayID.map { CGDisplayBounds($0) }
                    state.vddManager.inputGuard.configure(
                        blockLocalInput: true, confineToVirtualBoundsPts: bounds,
                        onEmergencyPanic: { [weak state] in
                            state?.physicalCurtain.close()
                            state?.vddManager.inputGuard.stop()
                            state?.requestStop()
                        })
                }

                if !wantVirtual, !lockedOrPreLogin, self.sessionMode != .loginWindow, let targetDisplayID {
                    if pickerPhysical == nil {
                        try state.physicalModes.apply(displayID: targetDisplayID,
                            requestedWidth: curCfg.requestedWidth, requestedHeight: curCfg.requestedHeight,
                            scalePercent: curCfg.streamScalePercent,
                            privacyCurtain: physicalPrivacy ? state.physicalCurtain : nil)
                    }
                    let bounds = CGDisplayBounds(targetDisplayID)
                    expectedLogicalW = Int(bounds.width.rounded())
                    expectedLogicalH = Int(bounds.height.rounded())
                    if physicalPrivacy {
                        state.vddManager.inputGuard.configure(blockLocalInput: true,
                            confineToVirtualBoundsPts: bounds,
                            onEmergencyPanic: { [weak state] in
                                state?.physicalCurtain.close()
                                state?.vddManager.inputGuard.stop()
                                state?.requestStop()
                            })
                    }
                }

                do {
                    CaptureAccessDiagnostics.log(mode: self.sessionMode, stage: "before-screen-capture")
                    state.lock.lock()
                    let latest = state.cfg
                    let superseded = latest.requestedWidth != curCfg.requestedWidth || latest.requestedHeight != curCfg.requestedHeight
                        || latest.streamScalePercent != curCfg.streamScalePercent || latest.fps != curCfg.fps
                        || latest.useVirtualDisplay != curCfg.useVirtualDisplay || latest.privacyScreen != curCfg.privacyScreen
                        || latest.extendDisplay != curCfg.extendDisplay || latest.preferHEVC != curCfg.preferHEVC
                        || latest.redirectAudio != curCfg.redirectAudio
                    if superseded {
                        state.configDirty = true; state.forceIDR = true
                        state.videoStartupRecovery.resetBudget()
                    }
                    state.lock.unlock()
                    if superseded {
                        fputs("[display-config] superseded capture skipped; applying latest viewer dimensions\n", stderr)
                        return true
                    }
                    let useLegacyLogin = legacyLoginWindow && !wantVirtual && targetDisplayID != nil
                    let scDisplay: SCDisplay?
                    let geom: DisplayGeometryInfo
                    if useLegacyLogin, let displayID = targetDisplayID {
                        scDisplay = nil
                        geom = try LegacyLoginScreenCapturer.geometry(displayID: displayID,
                            width: curCfg.requestedWidth, height: curCfg.requestedHeight)
                    } else {
                        let result = try ScreenCapturer.queryDisplayGeometry(
                        targetDisplayID: targetDisplayID,
                        requestedW: curCfg.requestedWidth,
                        requestedH: curCfg.requestedHeight,
                        exactStreamW: exactStreamW,
                        exactStreamH: exactStreamH,
                        expectedLogicalW: expectedLogicalW,
                        expectedLogicalH: expectedLogicalH,
                        requireSettledPhysicalMode: (self.sessionMode == .loginWindow && wantVirtual)
                            || (!wantVirtual && expectedLogicalW != nil)
                    )
                        scDisplay = result.0; geom = result.1
                    }
                    fputs("[display-config] applied requested=\(curCfg.requestedWidth)x\(curCfg.requestedHeight) displayID=\(geom.displayID) source=\(geom.pixelWidth)x\(geom.pixelHeight) output=\(geom.streamWidth)x\(geom.streamHeight) virtual=\(wantVirtual) privacy=\(curCfg.privacyScreen)\n", stdout)
                    fflush(stdout)

                    let vidEnc = try VideoEncoder(
                        width: geom.streamWidth,
                        height: geom.streamHeight,
                        fps: curCfg.fps,
                        bitrateBps: curCfg.effectiveBitrateBps,
                        preferHEVC: curCfg.preferHEVC,
                        seqAllocator: { state.videoSeqCounter.next() },
                        onEncodedFrame: { isIDR, isHEVC, ptsUs, seq, annexB in
                            state.lock.lock()
                            state.videoStartupRecovery.encodedFrame(generation: encoderGeneration)
                            state.lock.unlock()
                            let payload = StreamProtocol.encodeVideoFrame(
                                isIDR: isIDR,
                                isHEVC: isHEVC,
                                ptsUs: ptsUs,
                                seq: seq,
                                annexBData: annexB
                            )
                            if !sendPacket(MsgType.videoFrame.rawValue, payload) {
                                state.requestStop()
                            }
                        }
                    )

                    var aEnc: AudioStreamEncoder?
                    if curCfg.redirectAudio && self.sessionMode != .loginWindow {
                        let enc = AudioStreamEncoder { msgType, payload in
                            _ = sendPacket(msgType, payload)
                        }
                        enc.sendAudioInfoIfNeeded()
                        aEnc = enc
                    }

                    let onVideoFrame: (CVPixelBuffer, CMTime) -> Void = { pb, pts in
                            state.lock.lock()
                            let needIDR = state.forceIDR
                            if state.forceIDR { state.forceIDR = false }
                            let delayMs = state.paceDelayMs
                            state.lock.unlock()

                            if delayMs > 0 {
                                usleep(useconds_t(min(80, delayMs) * 1000))
                            }
                            vidEnc.encode(pixelBuffer: pb, pts: pts, forceKeyFrame: needIDR)
                        }
                    let cap: VideoCaptureSource
                    if useLegacyLogin {
                        cap = LegacyLoginScreenCapturer(geometry: geom, output: onVideoFrame)
                    } else {
                        guard let scDisplay else { return false }
                        cap = try ScreenCapturer(display: scDisplay, geometry: geom, fps: curCfg.fps,
                            captureAudio: curCfg.redirectAudio && self.sessionMode != .loginWindow,
                            excludeOwnWindows: physicalPrivacy && !wantVirtual,
                            onVideoFrame: onVideoFrame,
                            onAudioSample: (curCfg.redirectAudio && self.sessionMode != .loginWindow) ? {
                                aEnc?.processSampleBuffer($0)
                            } : nil)
                    }

                    let curMetrics = cursor.measureReferenceCursorMetrics(geometry: geom)
                    let videoInfo = StreamProtocol.encodeVideoInfo(
                        captureW: UInt16(min(65535, geom.pixelWidth)),
                        captureH: UInt16(min(65535, geom.pixelHeight)),
                        streamW: UInt16(min(65535, geom.streamWidth)),
                        streamH: UInt16(min(65535, geom.streamHeight)),
                        fps: UInt8(min(120, curCfg.fps)),
                        isHEVC: curCfg.preferHEVC,
                        cursorRefHeightPx: curMetrics.refHeightPx,
                        hostScalePercent: curMetrics.scalePercent
                    )
                    guard sendPacket(MsgType.videoInfo.rawValue, videoInfo) else {
                        vidEnc.close()
                        aEnc?.close()
                        return false
                    }
                    state.lock.lock()
                    state.videoStartupRecovery.captureStarting(generation: encoderGeneration, nowNs: DispatchTime.now().uptimeNanoseconds)
                    state.lock.unlock()
                    do { try cap.start() }
                    catch {
                        cap.stop()
                        vidEnc.close()
                        aEnc?.close()
                        throw error
                    }
                    if wantVirtual && !physicalPrivacy && self.sessionMode != .loginWindow {
                        state.vddManager.updateInputAndPrivacyGuards(
                            blockHostInput: curCfg.blockHostInput,
                            extendDisplay: curCfg.extendDisplay,
                            privacyScreen: curCfg.privacyScreen
                        )
                    }
                    audioMuteGuard.setMutedForRemote(wantAudioMute)

                    state.lock.lock()
                    state.activeGeometry = geom
                    state.lastCursorRefHeightPx = curMetrics.refHeightPx
                    state.lastHostScalePercent = curMetrics.scalePercent
                    state.encoder = vidEnc
                    state.audioEncoder = aEnc
                    state.capturer = cap
                    state.startedLockedOrPreLogin = lockedOrPreLogin
                    state.startedWithFallbackCanvas = false
                    state.captureStartedAtNs = DispatchTime.now().uptimeNanoseconds
                    let switchSpace = state.switchSpaceAfterCapture
                    state.switchSpaceAfterCapture = false
                    let firstSpace = state.firstSpaceAfterCapture
                    state.firstSpaceAfterCapture = false
                    let selection = state.pendingScreenSelection
                    state.pendingScreenSelection = nil
                    state.lock.unlock()
                    if let selection { finishScreenSelection(selection, geom) }
                    else if firstSpace { spaceSwitcher.first(geometry: geom) }
                    else if switchSpace { spaceSwitcher.next(geometry: geom) }

                    fputs("[session] \(useLegacyLogin ? "LegacyLoginCapture" : "ScreenCaptureKit") started: display=\(geom.pixelWidth)x\(geom.pixelHeight) stream=\(geom.streamWidth)x\(geom.streamHeight) @\(curCfg.fps)fps hevc=\(curCfg.preferHEVC) audio=\(curCfg.redirectAudio && self.sessionMode != .loginWindow) lockedOrPreLogin=\(lockedOrPreLogin)\n", stdout)
                    fflush(stdout)
                    return true
                } catch {
                    CaptureAccessDiagnostics.log(mode: self.sessionMode, stage: "screen-capture-failed", error: error)
                    if self.sessionMode == .loginWindow && wantVirtual && !physDisplays.isEmpty {
                        state.lock.lock()
                        let retryPhysical = state.preloginDisplay.recoverToPhysical(hasPhysical: true)
                        state.lock.unlock()
                        if retryPhysical {
                            fputs("[login-display] virtual capture failed; retrying physical screen without disconnecting\n", stderr)
                            fflush(stderr)
                            return startMedia(curCfg)
                        }
                    }
                    if self.sessionMode == .loginWindow || lockedOrPreLogin {
                        return startFallbackCanvas(error.localizedDescription)
                    }
                    throw error
                }
            } catch {
                // Session cleanup restores physical modes before removing privacy protection.
                fputs("[session] failed to start macOS capture/encode: \(error.localizedDescription)\n", stderr)
                fflush(stderr)
                return false
            }
        }

        guard startMedia(initialCfg) else {
            fputs("[desktop-retention] media startup failed inherited=\(state.preserveDesktop) display=\(desktopManager.currentDisplayID)\n", stderr)
            audioMuteGuard.restoreAll()
            spaceSwitcher.cancel()
            state.teardownAll()
            return
        }

        pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0)

        caretProbe.start(
            sessionMode: self.sessionMode,
            geometryProvider: {
                state.lock.lock()
                let g = state.activeGeometry
                let fb = state.startedWithFallbackCanvas
                state.lock.unlock()
                return (g, fb)
            },
            onSampleChanged: { sample in
                let payload = StreamProtocol.encodeCaretPos(
                    valid: sample.valid,
                    x: sample.x,
                    y: sample.y,
                    height: sample.height
                )
                _ = sendPacket(MsgType.caretPos.rawValue, payload)
            }
        )

        if let unlockPw = pendingUnlockPw {
            pendingUnlockPw = nil
            let accepted = unlockManager.dispatchOnce(
                passwordData: unlockPw,
                sessionMode: sessionMode,
                loginUser: loginUser,
                input: input,
                initialDelayMs: 120,
                onFinished: unlockFinished
            )
            if !accepted { unlockFinished(false) }
        }

        let recvThread = Thread { [weak self] in
            pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0)
            guard let self else { return }
            while !state.shouldStop(globalShutdown: self.shutdownFlag) {
                if !SocketIO.waitReadable(fd: clientFD, timeoutMs: 100) {
                    continue
                }
                guard let hdr = SocketIO.recvExact(fd: clientFD, count: 5) else {
                    state.requestStop()
                    break
                }
                let msgLen = Int(readUInt32BE(hdr, offset: 0))
                let msgType = hdr[4]
                if msgLen <= 0 || msgLen > ProtocolLimits.maxPacketBytes {
                    state.requestStop()
                    break
                }
                guard let body = SocketIO.recvExact(fd: clientFD, count: msgLen - 1) else {
                    state.requestStop()
                    break
                }

                state.lock.lock()
                let geom = state.activeGeometry
                let curCap = state.capturer
                let isExtendedSession = state.cfg.extendDisplay
                let automaticTransition = state.automaticUnlockPending && state.startedWithFallbackCanvas
                let captureChanging = state.captureChanging
                state.lock.unlock()

                // The viewer is retaining the old frame during layout adaptation.
                // Don't apply clicks or scrolling against its obsolete geometry;
                // button-up remains allowed so an existing drag cannot get stuck.
                if captureChanging && ([MsgType.mouseMove.rawValue, MsgType.mouseScroll.rawValue].contains(msgType)
                    || (msgType == MsgType.mouseButton.rawValue && body.count >= 2 && body[body.startIndex + 1] != 0)) {
                    continue
                }

                if automaticTransition && [MsgType.keyEvent.rawValue, MsgType.mouseMove.rawValue,
                    MsgType.mouseButton.rawValue, MsgType.mouseScroll.rawValue, MsgType.touchInput.rawValue,
                    MsgType.textInput.rawValue].contains(msgType) { continue }

                switch msgType {
                case MsgType.screenPickerRequest.rawValue:
                    guard let request = ScreenPickerRequest.decode(body) else { continue }
                    if self.sessionMode == .loginWindow || SessionState.current(mode: self.sessionMode).isLockedOrPreLogin || isExtendedSession {
                        sendPicker(ScreenPickerCatalog.response(requestId: request.requestId, error: "登录桌面后才能选择屏幕"))
                        continue
                    }
                    if request.action == "list" {
                        state.lock.lock(); let privacy = state.cfg.privacyScreen; state.lock.unlock()
                        screenPicker.list(requestId: request.requestId, currentDisplay: geom?.displayID ?? 0,
                            virtualDisplay: state.vddManager.currentDisplayID,
                            privacy: privacy, choices: { spaceSwitcher.choices(displayID: $0) },
                            currentPreview: { displayID in
                                state.lock.lock()
                                let capturer = state.capturer as? ScreenCapturer
                                state.lock.unlock()
                                guard capturer?.geometry.displayID == displayID else { return nil }
                                return capturer?.previewJPEG()
                            }, send: sendPicker)
                    } else if let display = request.displayId {
                        let choices = spaceSwitcher.choices(displayID: display)
                        let space = UInt64(request.spaceId ?? "0") ?? 0
                        guard CGDisplayIsActive(display) != 0,
                              CGDisplayVendorNumber(display) != DisplayTopologyPolicy.virtualVendorID || display == state.vddManager.currentDisplayID,
                              space == 0 || choices.contains(where: { $0.id == space }) else {
                            sendPicker(ScreenPickerCatalog.response(requestId: request.requestId, error: "该屏幕或桌面已失效，请刷新列表"))
                            continue
                        }
                        state.lock.lock()
                        if state.screenSelectionInFlight {
                            state.lock.unlock()
                            sendPicker(ScreenPickerCatalog.response(requestId: request.requestId, error: "正在切换屏幕，请稍候"))
                            continue
                        }
                        state.screenSelectionInFlight = true
                        state.pickerCaptureDisplayID = CGDisplayVendorNumber(display) == DisplayTopologyPolicy.virtualVendorID ? nil : display
                        if geom?.displayID == display {
                            state.lock.unlock()
                            if let geom { finishScreenSelection(request, geom) }
                        } else {
                            state.pendingScreenSelection = request
                            state.switchPhysicalDisplayRequested = false
                            state.firstSpaceAfterCapture = false
                            state.switchSpaceAfterCapture = false
                            state.configDirty = true
                            state.forceIDR = true
                            state.lock.unlock()
                        }
                    }
                case MsgType.hello.rawValue, MsgType.setVideoConfig.rawValue:
                    state.lock.lock()
                    let delta = state.cfg.applyVideoConfigPayload(body)
                    state.usedPrivacyScreen = state.usedPrivacyScreen || state.cfg.privacyScreen
                    let requested = state.cfg
                    if delta.reinitVideo || delta.audioChanged {
                        state.videoStartupRecovery.resetBudget()
                        state.configDirty = true
                        state.forceIDR = true
                    } else {
                        if delta.bitrateChanged {
                            state.bitrateDirty = true
                        }
                        if delta.inputBlockChanged {
                            state.inputBlockDirty = true
                        }
                    }
                    state.lock.unlock()
                    fputs("[display-config] received bytes=\(body.count) requested=\(requested.requestedWidth)x\(requested.requestedHeight) reinit=\(delta.reinitVideo) virtual=\(requested.useVirtualDisplay) privacy=\(requested.privacyScreen)\n", stdout)
                    fflush(stdout)

                case MsgType.requestIDR.rawValue:
                    state.lock.lock()
                    state.forceIDR = true
                    state.lock.unlock()
                    _ = curCap?.replayCachedFrameIfAvailable()

                case MsgType.setBitrateCap.rawValue:
                    state.lock.lock()
                    let capRes = state.cfg.applyBitrateCapPayload(body)
                    if capRes.changed {
                        state.bitrateDirty = true
                    }
                    state.paceDelayMs = capRes.paceDelayMs
                    state.lock.unlock()

                case MsgType.keyEvent.rawValue:
                    if body.count >= 3 {
                        let sc = readUInt16BE(body, offset: 0)
                        let kf = body[body.startIndex + 2]
                        input.injectKeyScancode(scancode: sc, isDown: (kf & 0x01) != 0, extended: (kf & 0x02) != 0)
                        caretProbe.notifyInputActivity()
                    }

                case MsgType.mouseMove.rawValue:
                    if body.count >= 4, let geom {
                        input.injectMouseMove(
                            geometry: geom,
                            x: readUInt16BE(body, offset: 0),
                            y: readUInt16BE(body, offset: 2)
                        )
                    }

                case MsgType.mouseButton.rawValue:
                    if body.count >= 6, let geom {
                        let i = body.startIndex
                        input.injectMouseButton(
                            geometry: geom,
                            button: body[i],
                            isDown: body[i + 1] != 0,
                            x: readUInt16BE(body, offset: 2),
                            y: readUInt16BE(body, offset: 4)
                        )
                        caretProbe.notifyInputActivity()
                    }

                case MsgType.mouseScroll.rawValue:
                    if body.count >= 4, let geom {
                        input.injectMouseScroll(
                            geometry: geom,
                            dx: readInt16BE(body, offset: 0),
                            dy: readInt16BE(body, offset: 2)
                        )
                    }

                case MsgType.specialAction.rawValue:
                    if let act = body.first {
                        if self.sessionMode == .loginWindow && !isExtendedSession && (act == SpecialAction.nextSpace || act == SpecialAction.nextPhysicalDisplay) {
                            state.lock.lock()
                            state.preloginDisplay.toggle()
                            state.configDirty = true
                            state.forceIDR = true
                            state.lock.unlock()
                            continue
                        }
                        if act == SpecialAction.nextSpace {
                            fputs("[spaces] 收到切换空间指令 (mode=\(self.sessionMode) display=\(geom?.displayID ?? 0))\n", stderr)
                            if self.sessionMode != .loginWindow {
                                state.lock.lock()
                                let needsPhysical = geom == nil
                                if !state.cfg.extendDisplay && needsPhysical {
                                    state.cfg.useVirtualDisplay = state.cfg.privacyScreen
                                    state.switchSpaceAfterCapture = true
                                    state.configDirty = true
                                }
                                let canSwitchNow = !state.cfg.extendDisplay && !needsPhysical
                                state.lock.unlock()
                                if canSwitchNow, let geom { spaceSwitcher.next(geometry: geom) }
                            }
                        } else if act == SpecialAction.nextPhysicalDisplay {
                            if let geom, CGDisplayVendorNumber(geom.displayID) == DisplayTopologyPolicy.virtualVendorID,
                               !isExtendedSession {
                                spaceSwitcher.next(geometry: geom)
                                continue
                            }
                            state.lock.lock()
                            if !state.cfg.extendDisplay && self.sessionMode != .loginWindow {
                                state.cfg.useVirtualDisplay = state.cfg.privacyScreen
                                state.switchPhysicalDisplayRequested = true
                                state.configDirty = true
                                state.forceIDR = true
                            }
                            state.lock.unlock()
                        } else if act == SpecialAction.disconnectLock {
                            state.requestStop(lockOnDisconnectExplicit: true)
                        } else if act == SpecialAction.extendDisconnect {
                            state.requestStop(extendDisconnectExplicit: true)
                        } else {
                            input.injectSpecialAction(act)
                            caretProbe.notifyInputActivity()
                        }
                    }

                case MsgType.clipboardText.rawValue:
                    if !body.isEmpty, let txt = String(data: body, encoding: .utf8) {
                        clipboard.applyRemoteClipboardText(txt)
                    }

                case MsgType.textInput.rawValue:
                    if !body.isEmpty, body.count <= ProtocolLimits.maxTextInputUtf8Bytes,
                       let txt = String(data: body, encoding: .utf8) {
                        input.injectUnicodeText(txt)
                        caretProbe.notifyInputActivity()
                    }

                case MsgType.unlockSession.rawValue:
                    if self.sessionMode == .loginWindow { continue }
                    guard SessionState.current(mode: self.sessionMode).isLockedOrPreLogin else {
                        unlockManager.observeUnlockedDesktop()
                        state.vddManager.resumePendingFullscreen()
                        continue
                    }
                    if !body.isEmpty {
                        state.lock.lock()
                        let alreadyPending = state.automaticUnlockPending
                        if !alreadyPending {
                            state.startedLockedOrPreLogin = true
                            state.unlockTransition.begin(nowNs: DispatchTime.now().uptimeNanoseconds,
                                passwordBytes: body.count, loginWindow: false)
                            state.configDirty = true
                        }
                        state.lock.unlock()
                        if alreadyPending { continue }
                        let accepted = unlockManager.dispatchOnce(
                            passwordData: body,
                            sessionMode: self.sessionMode,
                            loginUser: self.loginUser,
                            input: input,
                            initialDelayMs: 60,
                            onFinished: unlockFinished
                        )
                        if !accepted { unlockFinished(false) }
                    }

                case MsgType.touchInput.rawValue:
                    if let geom, let contacts = StreamProtocol.parseTouchFrame(body) {
                        input.injectTouchFrame(geometry: geom, contacts: contacts)
                        caretProbe.notifyInputActivity()
                    }

                case MsgType.lockStateRequest.rawValue:
                    if body.count == 8 {
                        let locked = SessionState.current(mode: self.sessionMode).isLockedOrPreLogin
                        if !locked {
                            unlockManager.observeUnlockedDesktop()
                            state.vddManager.resumePendingFullscreen()
                        }
                        var response = body
                        response.append(self.sessionMode == .loginWindow ? 2 : locked ? 1 : 0)
                        _ = sendPacket(MsgType.lockStateResult.rawValue, response)
                    }

                default:
                    break
                }
            }
        }
        recvThread.name = "beyondbridge-streamer-recv"
        recvThread.start()

        var lastClipCheckNs: UInt64 = 0
        var lastIdleRetryNs: UInt64 = DispatchTime.now().uptimeNanoseconds
        var lastLockCheckNs: UInt64 = 0
        var lastCursorMetricsCheckNs: UInt64 = 0
        var captureFailed = false

        while true {
            state.lock.lock()
            let unlockTimedOut = state.unlockTransition.expire(nowNs: DispatchTime.now().uptimeNanoseconds)
            if unlockTimedOut { state.configDirty = true }
            let done = state.stopSession || shutdownFlag()
            let needReinit = state.configDirty
            let needBitrate = state.bitrateDirty
            let needInputBlock = state.inputBlockDirty
            let needIDR = state.forceIDR
            let videoRecovery = state.videoStartupRecovery.poll(nowNs: DispatchTime.now().uptimeNanoseconds)
            let curCfg = state.cfg
            let curGeom = state.activeGeometry
            let curEnc = state.encoder
            let curCap = state.capturer
            let captureStartedAtNs = state.captureStartedAtNs
            let startedLocked = state.startedLockedOrPreLogin
            let usingFallback = state.startedWithFallbackCanvas
            if needReinit {
                state.configDirty = false
                state.bitrateDirty = false
                state.inputBlockDirty = false
            } else {
                if needBitrate { state.bitrateDirty = false }
                if needInputBlock { state.inputBlockDirty = false }
            }
            state.lock.unlock()

            if unlockTimedOut {
                unlockManager.cancel()
                fputs("[auth] unlock transition timed out; returning to manual input without disconnecting\n", stderr)
                fflush(stderr)
            }
            if done || SocketIO.isClosedNonBlocking(fd: clientFD) {
                break
            }

            if needReinit {
                if !startMedia(curCfg) {
                    captureFailed = true
                    break
                }
                continue
            }
            if videoRecovery == .rebuild {
                fputs("[capture-recovery] no encoded video within 3s; rebuilding capture/encoder inside current session\n", stderr)
                fflush(stderr)
                if !startMedia(curCfg) { captureFailed = true; break }
                continue
            }
            if videoRecovery == .exhausted {
                fputs("[capture-recovery] encoded video recovery exhausted after two rebuilds\n", stderr)
                fflush(stderr)
                captureFailed = true
                break
            }
            if needBitrate {
                curEnc?.setBitrate(curCfg.effectiveBitrateBps)
            }
            if needInputBlock {
                if self.sessionMode == .loginWindow { state.vddManager.inputGuard.stop() }
                else if state.vddManager.currentDisplayID != 0 {
                    state.vddManager.updateInputAndPrivacyGuards(
                        blockHostInput: curCfg.blockHostInput || curCfg.privacyScreen,
                        extendDisplay: curCfg.extendDisplay,
                        privacyScreen: false)
                    if curCfg.privacyScreen && !startedLocked && !curCfg.extendDisplay {
                        state.physicalCurtain.updatePhysical(enabled: true,
                            excludingDisplayID: state.vddManager.currentDisplayID)
                        state.vddManager.inputGuard.configure(blockLocalInput: true,
                            confineToVirtualBoundsPts: curGeom?.boundsPts,
                            onEmergencyPanic: { [weak state] in
                                state?.physicalCurtain.close()
                                state?.vddManager.inputGuard.stop()
                                state?.requestStop()
                            })
                    }
                } else {
                    let privacy = curCfg.privacyScreen && !startedLocked
                    state.vddManager.inputGuard.configure(
                        blockLocalInput: curCfg.blockHostInput || privacy,
                        confineToVirtualBoundsPts: privacy ? curGeom?.boundsPts : nil,
                        onEmergencyPanic: { [weak state] in
                            state?.physicalCurtain.close()
                            state?.vddManager.inputGuard.stop()
                        })
                }
            }

            let nowNs = DispatchTime.now().uptimeNanoseconds
            if self.sessionMode == .loginWindow, !usingFallback, state.vddManager.currentDisplayID != 0,
                captureStartedAtNs > 0, nowNs >= captureStartedAtNs,
                nowNs - captureStartedAtNs >= 3_000_000_000, let cap = curCap, !cap.hasEmittedAnyFrame() {
                let hasPhysical = !MacVirtualDisplayManager.activePhysicalDisplayIDs(excluding: state.vddManager.currentDisplayID).isEmpty
                state.lock.lock()
                let recovered = state.preloginDisplay.recoverToPhysical(hasPhysical: hasPhysical)
                if recovered { state.configDirty = true }
                state.lock.unlock()
                if recovered {
                    fputs("[login-display] no virtual frames; recovering physical login screen\n", stderr)
                    fflush(stderr)
                    continue
                }
            }
            if nowNs >= lastLockCheckNs, (nowNs - lastLockCheckNs) >= 250_000_000 {
                lastLockCheckNs = nowNs
                if !SessionState.current(mode: self.sessionMode).isLockedOrPreLogin {
                    unlockManager.observeUnlockedDesktop()
                    state.vddManager.resumePendingFullscreen()
                }
                if curCfg.redirectAudio && self.sessionMode != .loginWindow && !startedLocked && !usingFallback {
                    audioMuteGuard.syncActiveEndpoints()
                }
                if startedLocked {
                    let curSessSnap = SessionState.current(mode: self.sessionMode)
                    if !curSessSnap.isLockedOrPreLogin {
                        let wantsVirtualOrFallbackUpgrade = usingFallback || curCfg.useVirtualDisplay || curCfg.extendDisplay || curCfg.privacyScreen
                        if wantsVirtualOrFallbackUpgrade {
                            fputs("[session] 🔓 macOS unlocked; reconfiguring capture and virtual display topology\n", stdout)
                            fflush(stdout)
                            state.lock.lock()
                            state.configDirty = true
                            state.forceIDR = true
                            state.startedLockedOrPreLogin = false
                            state.lock.unlock()
                            continue
                        } else {
                            state.lock.lock()
                            state.startedLockedOrPreLogin = false
                            state.lock.unlock()
                        }
                    }
                }
            }
            if needIDR, nowNs >= lastIdleRetryNs, (nowNs - lastIdleRetryNs) >= 120_000_000 {
                lastIdleRetryNs = nowNs
                if let cap = curCap, cap.hasEmittedAnyFrame() {
                    _ = cap.replayCachedFrameIfAvailable()
                }
            }

            if let curGeom, let cursorPkt = cursor.poll(geometry: curGeom, enableCache: curCfg.enableCursorCache) {
                if !sendPacket(MsgType.cursorState.rawValue, cursorPkt) {
                    break
                }
            }

            if let curGeom, nowNs >= lastCursorMetricsCheckNs, (nowNs - lastCursorMetricsCheckNs) >= 1_000_000_000 {
                lastCursorMetricsCheckNs = nowNs
                let latestMetrics = cursor.measureReferenceCursorMetrics(geometry: curGeom)
                state.lock.lock()
                let changed = (latestMetrics.refHeightPx != state.lastCursorRefHeightPx ||
                               latestMetrics.scalePercent != state.lastHostScalePercent)
                if changed {
                    state.lastCursorRefHeightPx = latestMetrics.refHeightPx
                    state.lastHostScalePercent = latestMetrics.scalePercent
                }
                state.lock.unlock()
                if changed {
                    let pkt = StreamProtocol.encodeCursorMetrics(
                        refHeightPx: latestMetrics.refHeightPx,
                        hostScalePercent: latestMetrics.scalePercent
                    )
                    if !sendPacket(MsgType.cursorMetrics.rawValue, pkt) {
                        break
                    }
                }
            }

            if nowNs >= lastClipCheckNs, (nowNs - lastClipCheckNs) >= 250_000_000 {
                lastClipCheckNs = nowNs
                if let clipData = clipboard.pollLocalChange() {
                    if !sendPacket(MsgType.clipboardText.rawValue, clipData) {
                        break
                    }
                }
            }

            usleep(12_000)
        }

        state.lock.lock()
        state.stopSession = true
        let shouldLock = !state.restoringLocally && SessionDisconnectPolicy.shouldLock(explicitLock: state.explicitDisconnectLock,
            lockOnDisconnect: state.cfg.lockOnDisconnect, extend: state.cfg.extendDisplay,
            extendDisconnect: state.explicitExtendDisconnect, loginWindow: self.sessionMode == .loginWindow,
            serviceStopping: shutdownFlag())
        fputs("[session-end] mode=\(self.sessionMode) captureFailed=\(captureFailed) stopping=\(shutdownFlag()) explicitLock=\(state.explicitDisconnectLock) lockOnDisconnect=\(state.cfg.lockOnDisconnect) shouldLock=\(shouldLock)\n", stdout)
        fflush(stdout)
        state.lock.unlock()

        caretProbe.stop()
        audioMuteGuard.restoreAll()
        spaceSwitcher.cancel()
        state.preserveDesktop = RemoteDesktopRetentionPolicy.preserve(stopping: shutdownFlag(),
            extended: state.cfg.extendDisplay, aqua: sessionMode == .aqua,
            displayID: desktopManager.currentDisplayID, localMonitor: localDesktop.available,
            captureUncertain: ScreenCapturer.requiresProcessRecycle, localTakeover: state.restoringLocally)
        fputs("[desktop-retention] disconnect preserve=\(state.preserveDesktop) local=\(state.restoringLocally) display=\(desktopManager.currentDisplayID) monitor=\(localDesktop.available) recycle=\(ScreenCapturer.requiresProcessRecycle)\n", stderr)
        state.teardownAll()
        input.releaseAllModifiers()

        if shouldLock {
            input.lockMacScreen()
        }
        fputs("[main] client disconnected\n", stdout)
        fflush(stdout)
    }
}
