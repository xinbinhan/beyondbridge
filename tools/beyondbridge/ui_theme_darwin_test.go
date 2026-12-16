//go:build darwin

package main

import (
	"errors"
	"testing"
)

func TestDarwinSystemAppearance(t *testing.T) {
	for _, tc := range []struct {
		name  string
		style string
		err   error
		light bool
	}{
		{"dark", "Dark\n", nil, false},
		{"dark whitespace", " dark \n", nil, false},
		{"light missing preference", "", errors.New("domain/default pair does not exist"), true},
		{"light explicit", "Light", nil, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if got := darwinInterfaceStyleIsLight([]byte(tc.style), tc.err); got != tc.light {
				t.Fatalf("isLight = %v, want %v", got, tc.light)
			}
		})
	}
}
