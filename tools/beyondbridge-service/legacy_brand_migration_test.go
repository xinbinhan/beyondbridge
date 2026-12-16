package tunnel

import (
	"encoding/json"
	"os"
	"path/filepath"
	"testing"
)

func TestBrandMigrationPreservesIdentityAndRewritesStateDirectory(t *testing.T) {
	parent := t.TempDir()
	legacy := filepath.Join(parent, "ldq-remote")
	target := filepath.Join(parent, "beyondbridge")
	if err := os.MkdirAll(legacy, 0700); err != nil {
		t.Fatal(err)
	}
	identity := []byte(`{"certPem":"pinned-cert","keyPem":"private-key"}`)
	if err := os.WriteFile(filepath.Join(legacy, "host_identity.json"), identity, 0600); err != nil {
		t.Fatal(err)
	}
	stateJSON, _ := json.Marshal(legacy)
	config := []byte(`{"stateDir":` + string(stateJSON) + `,"room":"my-original-room"}`)
	if err := os.WriteFile(filepath.Join(legacy, serviceConfigFileName), config, 0600); err != nil {
		t.Fatal(err)
	}
	got := canonicalBrandStateDir(legacy)
	if got != target {
		t.Fatalf("target = %q", got)
	}
	data, err := os.ReadFile(filepath.Join(target, "host_identity.json"))
	if err != nil || string(data) != string(identity) {
		t.Fatalf("identity changed: %s %v", data, err)
	}
	cfg, err := LoadServiceConfig(filepath.Join(target, serviceConfigFileName))
	if err != nil || cfg.StateDir != target || cfg.Room != "my-original-room" {
		t.Fatalf("config migration: %+v %v", cfg, err)
	}
	if _, err := os.Stat(filepath.Join(legacy, "host_identity.json")); err != nil {
		t.Fatal("original must remain for rollback")
	}
	os.WriteFile(filepath.Join(legacy, "host_identity.json"), []byte("changed-old-key"), 0600)
	migrateBrandStateDir(target)
	data, _ = os.ReadFile(filepath.Join(target, "host_identity.json"))
	if string(data) != string(identity) {
		t.Fatal("repeated migration overwrote the live identity")
	}
}

func TestBrandMigrationDoesNotRedirectCustomStateDirectories(t *testing.T) {
	path := filepath.Join(t.TempDir(), "my-private-state")
	if canonicalBrandStateDir(path) != path {
		t.Fatal("custom state path changed")
	}
}

func TestBrandMigrationPreservesCertificateFingerprint(t *testing.T) {
	parent := t.TempDir()
	legacy := filepath.Join(parent, "ldq-remote")
	original, err := LoadOrCreateIdentity(filepath.Join(legacy, "host_identity.json"), "original")
	if err != nil {
		t.Fatal(err)
	}
	target := canonicalBrandStateDir(legacy)
	migrated, err := LoadOrCreateIdentity(filepath.Join(target, "host_identity.json"), "renamed")
	if err != nil {
		t.Fatal(err)
	}
	if original.Fingerprint != migrated.Fingerprint {
		t.Fatal("paired certificate changed")
	}
}
