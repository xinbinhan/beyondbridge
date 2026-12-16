//go:build windows

package main

import (
	"encoding/base64"
	"golang.org/x/sys/windows"
	"testing"
	"unsafe"
)

func TestWindowsLegacyBrandCredentialEntropy(t *testing.T) {
	original := []byte("private-node-旧版-key")
	entropy := []byte("ldq-remote-profile-secret-v1")
	input := windows.DataBlob{Size: uint32(len(original)), Data: &original[0]}
	extra := windows.DataBlob{Size: uint32(len(entropy)), Data: &entropy[0]}
	var output windows.DataBlob
	if err := windows.CryptProtectData(&input, nil, &extra, 0, nil, windows.CRYPTPROTECT_UI_FORBIDDEN, &output); err != nil {
		t.Fatal(err)
	}
	if output.Data == nil {
		t.Fatal("empty DPAPI result")
	}
	defer windows.LocalFree(windows.Handle(unsafe.Pointer(output.Data)))
	ciphertext := append([]byte(nil), unsafe.Slice(output.Data, output.Size)...)
	stored := dpapiSecretPrefix + base64.StdEncoding.EncodeToString(ciphertext)
	plain, migrate, err := unprotectProfileSecret(stored)
	if err != nil || plain != string(original) || !migrate {
		t.Fatalf("old credentials failed: migrate=%v err=%v", migrate, err)
	}
	updated, err := protectProfileSecret(plain)
	if err != nil {
		t.Fatal(err)
	}
	plain, migrate, err = unprotectProfileSecret(updated)
	if err != nil || plain != string(original) || migrate {
		t.Fatalf("new credentials failed: migrate=%v err=%v", migrate, err)
	}
	ciphertext[len(ciphertext)-1] ^= 1
	if _, _, err := unprotectProfileSecret(dpapiSecretPrefix + base64.StdEncoding.EncodeToString(ciphertext)); err == nil {
		t.Fatal("accepted corrupt credential")
	}
}
