package main

import "testing"

func TestCapturePermissionDiagnostics(t *testing.T) {
	for _, tc := range []struct {
		raw               string
		screen, ax, valid bool
	}{
		{`{"screenRecordingGranted":true,"accessibilityGranted":true}`, true, true, true},
		{`{"screenRecordingGranted":false,"accessibilityGranted":true}`, false, true, true},
		{`{"screenRecordingGranted":false,"accessibilityGranted":false}`, false, false, true},
		{`{}`, false, false, false},
		{`{"screenRecordingGranted":true}`, false, false, false},
		{`{"screenRecordingGranted":"true","accessibilityGranted":true}`, false, false, false},
		{`helper failed`, false, false, false},
	} {
		screen, ax, valid := parseCapturePermissionDiagnostics([]byte(tc.raw))
		if screen != tc.screen || ax != tc.ax || valid != tc.valid {
			t.Fatalf("%s: got %v %v %v", tc.raw, screen, ax, valid)
		}
	}
}
