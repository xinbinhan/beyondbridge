package main

import (
	"bytes"
	"encoding/base64"
	"image/jpeg"
	"os"
	"testing"
)

func TestSessionThumbnailPersistsAndTakesPriorityOverWallpaper(t *testing.T) {
	dir := t.TempDir()
	a := &App{}
	raw := make([]byte, 256*144*4)
	for i := 0; i < len(raw); i += 4 {
		raw[i+2] = 255
	}
	if !a.saveSessionThumbnail(dir, "rdp-host", base64.StdEncoding.EncodeToString(raw)) {
		t.Fatal("thumbnail not saved")
	}
	if !a.saveHostWallpaperBytes(dir, "rdp-host", "", []byte("wallpaper fallback")) {
		t.Fatal("wallpaper not saved")
	}
	// A new process must show the saved session, rather than the wallpaper.
	restarted := &App{}
	previews := restarted.loadHostWallpapersLocked(dir, []RemoteHostProfile{{ID: "rdp-host"}})
	encoded := previews["rdp-host"]
	const prefix = "data:image/jpeg;base64,"
	if len(encoded) <= len(prefix) {
		t.Fatal("no persistent preview")
	}
	data, err := base64.StdEncoding.DecodeString(encoded[len(prefix):])
	if err != nil {
		t.Fatal(err)
	}
	img, err := jpeg.Decode(bytes.NewReader(data))
	if err != nil {
		t.Fatal(err)
	}
	r, g, b, _ := img.At(0, 0).RGBA()
	if r < 60000 || g > 1000 || b > 1000 {
		t.Fatal("BGRA channels were not converted correctly")
	}
	if img.Bounds().Dx() != 256 || img.Bounds().Dy() != 144 {
		t.Fatal("wrong preview size")
	}
	restarted.deleteHostWallpaperThumbnail(dir, "rdp-host")
	if _, err := os.Stat(wallpaperThumbnailFilePath(dir, "rdp-host-session")); !os.IsNotExist(err) {
		t.Fatal("session preview was not removed")
	}
}

func TestSessionThumbnailRejectsMalformedPixels(t *testing.T) {
	a := &App{}
	dir := t.TempDir()
	for _, raw := range []string{"", "invalid", base64.StdEncoding.EncodeToString([]byte{1, 2, 3, 4})} {
		if a.saveSessionThumbnail(dir, "host", raw) {
			t.Fatal("accepted malformed pixels")
		}
	}
}
