//go:build !windows

package main

import (
	"crypto/aes"
	"crypto/cipher"
	"encoding/base64"
	"strings"
	"testing"
)

func TestLegacyBrandCredentialAuthenticationContext(t *testing.T) {
	localSecretMu.Lock()
	previous := append([]byte(nil), localSecretKey...)
	key := []byte("0123456789abcdef0123456789abcdef")
	localSecretKey = append([]byte(nil), key...)
	localSecretMu.Unlock()
	defer func() { localSecretMu.Lock(); localSecretKey = previous; localSecretMu.Unlock() }()
	block, err := aes.NewCipher(key)
	if err != nil {
		t.Fatal(err)
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		t.Fatal(err)
	}
	nonce := make([]byte, gcm.NonceSize())
	original := "private-node-token-旧版"
	sealed := gcm.Seal(nonce, nonce, []byte(original), []byte("ldq-remote-profile-secret-v1"))
	old := localSecretPrefix + base64.StdEncoding.EncodeToString(sealed)
	plain, migrate, err := unprotectProfileSecret(old)
	if err != nil || plain != original || !migrate {
		t.Fatalf("legacy credential unreadable: migrate=%v err=%v", migrate, err)
	}
	updated, err := protectProfileSecret(plain)
	if err != nil || updated == old {
		t.Fatal("credential was not re-encrypted")
	}
	plain, migrate, err = unprotectProfileSecret(updated)
	if err != nil || plain != original || migrate {
		t.Fatalf("current credential failed: migrate=%v err=%v", migrate, err)
	}
	bad := append([]byte(nil), sealed...)
	bad[len(bad)-1] ^= 1
	if _, _, err = unprotectProfileSecret(localSecretPrefix + base64.StdEncoding.EncodeToString(bad)); err == nil {
		t.Fatal("accepted tampered credential")
	}
	unrelated := gcm.Seal(nonce, nonce, []byte(original), []byte("unrelated-context"))
	if _, _, err = unprotectProfileSecret(localSecretPrefix + base64.StdEncoding.EncodeToString(unrelated)); err == nil {
		t.Fatal("accepted unrelated context")
	}
	if strings.Contains(updated, original) {
		t.Fatal("plaintext credential persisted")
	}
}
