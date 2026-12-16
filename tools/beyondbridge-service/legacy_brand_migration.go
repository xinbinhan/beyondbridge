package tunnel

import (
 "os"
 "path/filepath"
 "strings"
)

// These names are retained only to find existing identities and configuration.
var legacyBrandStateNames = []string{"ldq-remote", "ldq-tunnel"}

func migrateBrandStateDir(target string) {
 for _, oldName := range legacyBrandStateNames {
  old := filepath.Join(filepath.Dir(target), oldName)
  st, err := os.Lstat(old)
  if err != nil || !st.IsDir() || st.Mode()&os.ModeSymlink != 0 { continue }
  migrateLegacyStateDir(old, target)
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
 if err != nil { return ServiceConfig{}, false }
 cfg, err := LoadServiceConfig(ServiceConfigPath(dir))
 if err != nil || strings.TrimSpace(cfg.ServerAddr) == "" { return ServiceConfig{}, false }
 cfg.StateDir = canonicalBrandStateDir(dir)
 return cfg, true
}
