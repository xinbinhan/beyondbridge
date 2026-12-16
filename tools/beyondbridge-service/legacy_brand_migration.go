package tunnel

import (
	"os"
	"path/filepath"
	"strings"
)

// These names are retained only to find existing identities and configuration.
var legacyBrandStateNames = []string{"ldq-remote", "ldq-tunnel"}

func migrateBrandStateDir(target string) {
	marker := filepath.Join(target, ".brand-migration-v1")
	if _, err := os.Stat(marker); err == nil {
		return
	}
	found := false
	for _, oldName := range legacyBrandStateNames {
		old := filepath.Join(filepath.Dir(target), oldName)
		st, err := os.Lstat(old)
		if err != nil || !st.IsDir() || st.Mode()&os.ModeSymlink != 0 {
			continue
		}
		migrateLegacyStateDir(old, target)
		found = true
		entries, _ := os.ReadDir(old)
		for _, entry := range entries {
			if entry.IsDir() || entry.Type()&os.ModeSymlink != 0 || strings.HasSuffix(entry.Name(), ".tmp") {
				continue
			}
			if _, err := os.Stat(filepath.Join(target, entry.Name())); err != nil {
				return
			}
		}
	}
	if found {
		_ = os.WriteFile(marker, []byte("legacy configuration copied; original retained for rollback\n"), 0600)
	}
}

func canonicalBrandStateDir(path string) string {
	for _, oldName := range legacyBrandStateNames {
		if strings.EqualFold(filepath.Base(filepath.Clean(path)), oldName) {
			target := filepath.Join(filepath.Dir(filepath.Clean(path)), "beyondbridge")
			migrateBrandStateDir(target)
			return target
		}
	}
	return path
}

func ResolveLegacyBrandServiceConfig() (ServiceConfig, bool) {
	if info, ok := legacyBrandInstalledInfo(); ok {
		cfg := ResolveInstalledServiceConfig(info)
		cfg.StateDir = canonicalBrandStateDir(cfg.StateDir)
		return cfg, strings.TrimSpace(cfg.ServerAddr) != ""
	}
	dir, err := ResolveServiceStateDir("")
	if err != nil {
		return ServiceConfig{}, false
	}
	cfg, err := LoadServiceConfig(ServiceConfigPath(dir))
	if err != nil || strings.TrimSpace(cfg.ServerAddr) == "" {
		return ServiceConfig{}, false
	}
	cfg.StateDir = canonicalBrandStateDir(dir)
	return cfg, true
}
