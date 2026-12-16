//go:build !windows && !darwin

package main

func detectSystemAppsUseLightTheme() bool {
	return false
}

func applyOwnMainWindowDWMTheme(_ bool) {
}
