//go:build !windows && !darwin

package tunnel

func legacyBrandInstalledInfo() (ServiceStatusInfo, bool) { return ServiceStatusInfo{}, false }
