//go:build darwin

package tunnel

import (
	"os"
	"path/filepath"
)

func legacyBrandInstalledInfo() (ServiceStatusInfo, bool) {
	paths := []string{
		"/Library/LaunchDaemons/com.ldq.remote.service.plist",
		filepath.Join(DarwinSystemStateDir, "migration-backup", "LaunchDaemons-com.ldq.remote.service.plist"),
	}
	if home, err := os.UserHomeDir(); err == nil {
		paths = append(paths, filepath.Join(home, "Library", "LaunchAgents", "com.ldq.remote.service.plist"))
	}
	paths = append(paths, filepath.Join(DarwinSystemStateDir, "migration-backup", "LaunchAgents-com.ldq.remote.service.plist"))
	return legacyBrandInstalledInfoFromPlists(paths)
}
