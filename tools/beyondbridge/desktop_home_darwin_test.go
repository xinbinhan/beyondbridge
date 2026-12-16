//go:build darwin

package main

import (
	"os"
	"os/user"
	"path/filepath"
	"strconv"
	"testing"
)

func TestDesktopRepairsInheritedRootHome(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("requires ordinary desktop user")
	}
	u, err := user.LookupId(strconv.Itoa(os.Geteuid()))
	if err != nil {
		t.Fatal(err)
	}
	t.Setenv("HOME", "/var/root")
	if err := normalizeDesktopUserHome(); err != nil {
		t.Fatal(err)
	}
	if got := os.Getenv("HOME"); got != u.HomeDir {
		t.Fatalf("HOME = %q, want %q", got, u.HomeDir)
	}
	got, err := os.UserConfigDir()
	if err != nil {
		t.Fatal(err)
	}
	if got != filepath.Join(u.HomeDir, "Library", "Application Support") {
		t.Fatalf("config directory = %q", got)
	}
}
