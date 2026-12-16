package main

import "encoding/json"

func parseCapturePermissionDiagnostics(raw []byte) (screen, accessibility, valid bool) {
	var result struct {
		Screen        *bool `json:"screenRecordingGranted"`
		Accessibility *bool `json:"accessibilityGranted"`
	}
	if json.Unmarshal(raw, &result) != nil || result.Screen == nil || result.Accessibility == nil {
		return false, false, false
	}
	return *result.Screen, *result.Accessibility, true
}
