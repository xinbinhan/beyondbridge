//go:build !windows

package tunnel

func legacyBrandInstalledInfo() (ServiceStatusInfo, bool) { return ServiceStatusInfo{}, false }
