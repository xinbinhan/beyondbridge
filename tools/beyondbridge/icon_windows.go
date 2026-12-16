//go:build windows

package main

import (
	"unsafe"

	"golang.org/x/sys/windows"
)

const (
	smCxSmIcon = 49
	smCySmIcon = 50
)

var (
	user32IconDLL           = windows.NewLazySystemDLL("user32.dll")
	procCreateIconFromResEx = user32IconDLL.NewProc("CreateIconFromResourceEx")
	procGetSystemMetrics    = user32IconDLL.NewProc("GetSystemMetrics")
	procDestroyIcon         = user32IconDLL.NewProc("DestroyIcon")
)

// createMinimalAppIcon loads the Beyond Bridge mark at the system small-icon DPI.
func createMinimalAppIcon(online bool) windows.Handle {
	cx := int(getSmallIconMetric(smCxSmIcon, 32))
	cy := int(getSmallIconMetric(smCySmIcon, 32))
	size := cx
	if cy > size {
		size = cy
	}
	if size < 16 {
		size = 16
	} else if size > 64 {
		size = 64
	}

	style := "standby"
	if online {
		style = "online"
	}
	raw := brandTrayPNG(size, style)
	if len(raw) == 0 {
		return 0
	}
	h, _, _ := procCreateIconFromResEx.Call(
		uintptr(unsafe.Pointer(&raw[0])),
		uintptr(len(raw)),
		1,          // fIcon = TRUE
		0x00030000, // dwVersion
		uintptr(cx),
		uintptr(cy),
		0x00008000,
	)
	return windows.Handle(h)
}

func getSmallIconMetric(metric int, fallback uintptr) uintptr {
	v, _, _ := procGetSystemMetrics.Call(uintptr(metric))
	if v == 0 {
		return fallback
	}
	return v
}

func destroyAppIcon(h windows.Handle) {
	if h != 0 {
		_, _, _ = procDestroyIcon.Call(uintptr(h))
	}
}
