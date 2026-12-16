//go:build darwin

package main

import (
	"fmt"
	"os"
	"os/user"
	"strconv"
)

// Installer helpers may pass root's HOME through launchctl asuser. Resolve the
// actual process identity before any preferences, identities or keys are loaded.
// A root LoginWindow session agent must retain its own home directory.
func normalizeDesktopUserHome() error {
	if os.Geteuid() == 0 {
		return nil
	}
	u, err := user.LookupId(strconv.Itoa(os.Geteuid()))
	if err != nil {
		return fmt.Errorf("lookup effective user: %w", err)
	}
	if u.HomeDir == "" {
		return fmt.Errorf("effective user has no home directory")
	}
	return os.Setenv("HOME", u.HomeDir)
}
