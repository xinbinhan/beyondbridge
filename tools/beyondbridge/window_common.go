package main

import "strings"

const (
	mainWindowTitle        = "BB远控控制台"
	singleInstanceUniqueID = "com.beyondbridge.remote.desktop.control"
)

func hasMinimizedArg(args []string) bool {
	for _, a := range args {
		trimmed := strings.TrimSpace(a)
		if strings.EqualFold(trimmed, "-minimized") || strings.EqualFold(trimmed, "--minimized") {
			return true
		}
	}
	return false
}
