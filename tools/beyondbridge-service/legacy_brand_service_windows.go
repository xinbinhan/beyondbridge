//go:build windows

package tunnel

import "golang.org/x/sys/windows/svc/mgr"

func legacyBrandInstalledInfo() (ServiceStatusInfo, bool) {
	manager, err := mgr.Connect()
	if err != nil {
		return ServiceStatusInfo{}, false
	}
	defer manager.Disconnect()
	for _, name := range []string{"LdqRemoteService", "LdqTunnelService"} {
		service, err := manager.OpenService(name)
		if err != nil {
			continue
		}
		info, err := inspectService(service)
		service.Close()
		if err == nil {
			return info, true
		}
	}
	return ServiceStatusInfo{}, false
}
