package main

import (
	"embed"
	"fmt"
)

//go:embed assets/tray/*.png
var brandTrayIcons embed.FS

func brandTrayPNG(size int, style string) []byte {
	best := 64
	for _, candidate := range []int{16, 18, 20, 24, 32, 36, 48, 64} {
		if candidate >= size {
			best = candidate
			break
		}
	}
	raw, _ := brandTrayIcons.ReadFile(fmt.Sprintf("assets/tray/%s-%d.png", style, best))
	return raw
}
