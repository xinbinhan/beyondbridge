//go:build darwin && cgo

package main

/*
#cgo darwin LDFLAGS: -framework ApplicationServices -framework CoreGraphics
#include <stdbool.h>
#include <ApplicationServices/ApplicationServices.h>
#include <CoreGraphics/CoreGraphics.h>

static bool beyondbridgeHasMacAccessibility(void) {
	return AXIsProcessTrusted();
}

static bool beyondbridgeHasMacScreenRecording(void) {
	return CGPreflightScreenCaptureAccess();
}
*/
import "C"

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"time"

	tunnel "com.beyondbridge/beyondbridge-tunnel"
)

// MacPermissionsStatus describes macOS TCC grants and system daemon capabilities.
type MacPermissionsStatus struct {
	ScreenRecordingGranted  bool `json:"screenRecordingGranted"`
	AccessibilityGranted    bool `json:"accessibilityGranted"`
	SystemDaemonInstalled   bool `json:"systemDaemonInstalled"`
	SystemDaemonNeedsRepair bool `json:"systemDaemonNeedsRepair"`
	FileVaultEnabled        bool `json:"fileVaultEnabled"`
}

type cachedFileSHA struct {
	size      int64
	modTimeNs int64
	sum       string
}

var (
	fileSHACacheMu        sync.Mutex
	fileSHACache          = make(map[string]cachedFileSHA)
	permissionProbeMu     sync.Mutex
	permissionProbeAt     time.Time
	permissionProbeScreen bool
	permissionProbeAX     bool
	permissionProbeValid  bool
)

// TCC preflight answers can remain stale in a long-running GUI after granting
// access. Check a fresh instance of the actual capture helper as well.
func queryFreshCapturePermissions() (screen, accessibility, valid bool) {
	permissionProbeMu.Lock()
	defer permissionProbeMu.Unlock()
	if time.Since(permissionProbeAt) < 2*time.Second {
		return permissionProbeScreen, permissionProbeAX, permissionProbeValid
	}
	permissionProbeAt = time.Now()
	permissionProbeValid = false
	svc := FindTunnelBinaryPath()
	if svc == "" {
		return false, false, false
	}
	helper := resolveDarwinBundleHelperPath(filepath.Dir(svc), "beyondbridge-streamer")
	if helper == "" {
		return false, false, false
	}
	ctx, cancel := context.WithTimeout(context.Background(), 1500*time.Millisecond)
	defer cancel()
	raw, err := exec.CommandContext(ctx, helper, "--check-permissions").Output()
	if err != nil {
		return false, false, false
	}
	permissionProbeScreen, permissionProbeAX, permissionProbeValid = parseCapturePermissionDiagnostics(raw)
	return permissionProbeScreen, permissionProbeAX, permissionProbeValid
}

func cachedFileSHA256(path string) (string, error) {
	st, err := os.Stat(path)
	if err != nil {
		return "", err
	}
	if st.IsDir() {
		return "", os.ErrInvalid
	}
	size := st.Size()
	modNs := st.ModTime().UnixNano()

	fileSHACacheMu.Lock()
	if hit, ok := fileSHACache[path]; ok && hit.size == size && hit.modTimeNs == modNs && hit.sum != "" {
		fileSHACacheMu.Unlock()
		return hit.sum, nil
	}
	fileSHACacheMu.Unlock()

	f, err := os.Open(path)
	if err != nil {
		return "", err
	}
	defer f.Close()
	h := sha256.New()
	if _, err := io.Copy(h, f); err != nil {
		return "", err
	}
	sum := hex.EncodeToString(h.Sum(nil))

	fileSHACacheMu.Lock()
	fileSHACache[path] = cachedFileSHA{size: size, modTimeNs: modNs, sum: sum}
	fileSHACacheMu.Unlock()
	return sum, nil
}

func resolveDarwinDesktopBundleExeIfPresent() string {
	if exe, err := resolveDesktopExecutablePath(); err == nil && strings.TrimSpace(exe) != "" {
		clean := filepath.Clean(exe)
		if filepath.Base(clean) == "beyondbridge" && strings.EqualFold(filepath.Base(filepath.Dir(clean)), "MacOS") {
			if st, stErr := os.Stat(clean); stErr == nil && !st.IsDir() {
				return clean
			}
		}
	}
	if bundleSvc := FindTunnelBinaryPath(); bundleSvc != "" {
		cand := filepath.Join(filepath.Dir(bundleSvc), "beyondbridge")
		if st, stErr := os.Stat(cand); stErr == nil && !st.IsDir() {
			return cand
		}
	}
	const canonicalAppDesktop = "/Applications/BB远控.app/Contents/MacOS/beyondbridge"
	if st, err := os.Stat(canonicalAppDesktop); err == nil && !st.IsDir() {
		return canonicalAppDesktop
	}
	return ""
}

func darwinSystemDaemonNeedsRepair() bool {
	// Legacy shared /Library/LaunchAgents/com.beyondbridge.remote.agent.plist must be migrated.
	if _, err := os.Stat(tunnel.DarwinSystemSessionAgentPlistPath); err == nil {
		return true
	}

	lwRaw, err := os.ReadFile(tunnel.DarwinLoginWindowAgentPlistPath)
	if err != nil {
		return true
	}
	lwMeta, pErr := tunnel.ParseLaunchAgentPlistFull(lwRaw)
	if pErr != nil || lwMeta.LogPath != "" || len(lwMeta.ProgramArgs) == 0 {
		return true
	}

	if userPlistPath, uErr := tunnel.DarwinUserSessionAgentPlistPath(); uErr == nil && userPlistPath != "" {
		uRaw, urErr := os.ReadFile(userPlistPath)
		if urErr != nil {
			return true
		}
		uMeta, upErr := tunnel.ParseLaunchAgentPlistFull(uRaw)
		if upErr != nil || uMeta.LogPath != "" || len(uMeta.ProgramArgs) == 0 {
			return true
		}
		if _, stErr := os.Stat(uMeta.ProgramArgs[0]); stErr != nil {
			return true
		}
		if desktopExe := resolveDarwinDesktopBundleExeIfPresent(); desktopExe != "" && filepath.Clean(uMeta.ProgramArgs[0]) != filepath.Clean(desktopExe) {
			return true
		}
	}

	if bundleSvc := FindTunnelBinaryPath(); bundleSvc != "" {
		sysSvc := filepath.Join(tunnel.DarwinSystemStateDir, "bin", "beyondbridge-service")
		if bSum, errB := cachedFileSHA256(bundleSvc); errB == nil {
			sSum, errS := cachedFileSHA256(sysSvc)
			if errS != nil || bSum != sSum {
				return true
			}
		}
		bundleStreamer := resolveDarwinBundleHelperPath(filepath.Dir(bundleSvc), "beyondbridge-streamer")
		if bStrSum, errB := cachedFileSHA256(bundleStreamer); errB == nil {
			sysStreamer := filepath.Join(tunnel.DarwinSystemStateDir, "bin", "beyondbridge-streamer")
			sStrSum, errS := cachedFileSHA256(sysStreamer)
			if errS != nil || bStrSum != sStrSum {
				return true
			}
		}
	}

	return false
}

// QueryMacPermissions reads current Screen Recording, Accessibility, Daemon, and FileVault status.
func QueryMacPermissions() MacPermissionsStatus {
	_, err := os.Stat("/Library/LaunchDaemons/com.beyondbridge.remote.service.plist")
	daemonInstalled := err == nil
	screen := bool(C.beyondbridgeHasMacScreenRecording())
	ax := bool(C.beyondbridgeHasMacAccessibility())
	if freshScreen, freshAX, valid := queryFreshCapturePermissions(); valid {
		screen, ax = freshScreen, freshAX
	}
	return MacPermissionsStatus{
		ScreenRecordingGranted:  screen,
		AccessibilityGranted:    ax,
		SystemDaemonInstalled:   daemonInstalled,
		SystemDaemonNeedsRepair: daemonInstalled && darwinSystemDaemonNeedsRepair(),
		FileVaultEnabled:        tunnel.QueryDarwinFileVaultActive(),
	}
}

// OpenMacPrivacySettingsPane opens System Settings directly on the requested Privacy & Security pane.
func OpenMacPrivacySettingsPane(kind string) error {
	target := "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
	switch strings.ToLower(strings.TrimSpace(kind)) {
	case "screen", "screen_recording", "screenrecording":
		target = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
	}
	return exec.Command("open", target).Start()
}
