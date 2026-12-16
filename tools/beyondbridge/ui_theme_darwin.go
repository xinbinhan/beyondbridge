//go:build darwin

package main

import (
	"context"
	"os/exec"
	"strings"
	"time"
)

func detectSystemAppsUseLightTheme() bool {
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	// macOS omits AppleInterfaceStyle in light appearance; dark appearance
	// stores "Dark". Read the current user's preference, not root's domain.
	raw, err := exec.CommandContext(ctx, "/usr/bin/defaults", "read", "-g", "AppleInterfaceStyle").Output()
	return darwinInterfaceStyleIsLight(raw, err)
}

func darwinInterfaceStyleIsLight(raw []byte, err error) bool {
	return err != nil || !strings.EqualFold(strings.TrimSpace(string(raw)), "Dark")
}

func applyOwnMainWindowDWMTheme(_ bool) {}
