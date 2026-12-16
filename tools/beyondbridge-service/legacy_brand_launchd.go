package tunnel

import "os"

// Read the original or installer backup plist without executing its contents.
func legacyBrandInstalledInfoFromPlists(paths []string) (ServiceStatusInfo, bool) {
	for _, path := range paths {
		info, err := os.Lstat(path)
		if err != nil || !info.Mode().IsRegular() {
			continue
		}
		raw, err := os.ReadFile(path)
		if err != nil {
			continue
		}
		meta, err := ParseLaunchAgentPlistFull(raw)
		if err != nil {
			continue
		}
		command := FormatServiceCommandLine(meta.ProgramArgs)
		cfg, ok := ParseServiceBinaryCommand(command)
		if !ok || cfg.ServerAddr == "" {
			continue
		}
		return ServiceStatusInfo{Installed: true, Name: meta.Label, BinaryPath: command, LogPath: meta.LogPath}, true
	}
	return ServiceStatusInfo{}, false
}
