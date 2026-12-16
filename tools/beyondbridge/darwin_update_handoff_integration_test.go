//go:build darwin

package main

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"
)

// CI root job writes markers only; it never installs apps or changes services.
func TestMacOSRootUpdateWorkerLaunchAndCleanup(t *testing.T) {
	if os.Getenv("GITHUB_ACTIONS") != "true" {
		t.Skip("launchd integration is CI-only")
	}
	d := t.TempDir()
	label := "com.beyondbridge.remote.update-test." + strconv.Itoa(os.Getpid()) + "." + strconv.FormatInt(time.Now().UnixNano(), 10)
	ready := filepath.Join(d, darwinUpdateReadyFile)
	readyTmp := ready + ".tmp"
	ack := filepath.Join(d, darwinUpdateAckFile)
	done := filepath.Join(d, "done")
	userUIDPath := filepath.Join(d, "user-uid")
	worker := filepath.Join(d, "worker's test.sh")
	// Match the production worker's atomic publication, so the poller cannot
	// observe the empty file created by shell redirection before id writes it.
	fixture := fmt.Sprintf(`#!/bin/bash
/usr/bin/id -u > %s
/bin/chmod 644 %s
/bin/mv %s %s
for i in $(/usr/bin/seq 1 100); do
 if [ -f %s ]; then
  /bin/launchctl asuser %d /usr/bin/sudo -H -u '#%d' /usr/bin/id -u > %s || exit 1
  /bin/chmod 644 %s
  /usr/bin/printf done > %s
  exit 0
 fi
 /bin/sleep 0.1
done
exit 1
`, shellSingleQuote(readyTmp), shellSingleQuote(readyTmp), shellSingleQuote(readyTmp), shellSingleQuote(ready), shellSingleQuote(ack), os.Getuid(), os.Getuid(), shellSingleQuote(userUIDPath), shellSingleQuote(userUIDPath), shellSingleQuote(done))
	if e := os.WriteFile(worker, []byte(fixture), 0755); e != nil {
		t.Fatal(e)
	}
	log := filepath.Join(d, "launch.log")
	if e := os.WriteFile(log, nil, 0600); e != nil {
		t.Fatal(e)
	}
	bootstrap := filepath.Join(d, "launch-root.sh")
	if e := os.WriteFile(bootstrap, []byte(buildDarwinUpdateBootstrap(worker, d, log, label)), 0755); e != nil {
		t.Fatal(e)
	}
	t.Cleanup(func() { _ = exec.Command("/usr/bin/sudo", "-n", "/bin/launchctl", "bootout", "system/"+label).Run() })
	if out, e := exec.Command("/usr/bin/sudo", "-n", "/bin/bash", bootstrap).CombinedOutput(); e != nil {
		t.Fatalf("submit: %v %s", e, out)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	if e := waitDarwinUpdateHandoff(ctx, d, true, log); e != nil {
		out, _ := exec.Command("/usr/bin/sudo", "-n", "/bin/launchctl", "print", "system/"+label).CombinedOutput()
		t.Logf("launchd state: %s", out)
		out, _ = exec.Command("/usr/bin/sudo", "-n", "/bin/cat", log).CombinedOutput()
		t.Logf("root launch log: %s", out)
		t.Fatal(e)
	}
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		if raw, e := os.ReadFile(done); e == nil && strings.TrimSpace(string(raw)) == "done" {
			if e := exec.Command("/usr/bin/sudo", "-n", "/bin/launchctl", "print", "system/"+label).Run(); e != nil {
				raw, err := os.ReadFile(userUIDPath)
				if err != nil || strings.TrimSpace(string(raw)) != strconv.Itoa(os.Getuid()) {
					t.Fatalf("GUI handoff retained wrong uid: %s %v", raw, err)
				}
				return
			}
		}
		time.Sleep(50 * time.Millisecond)
	}
	t.Fatal("worker did not finish or remove job")
}

func TestDarwinGeneratedUpdateScriptsParse(t *testing.T) {
	d := t.TempDir()
	worker := filepath.Join(d, "worker.sh")
	plan := darwinUpdatePlan{PkgKind: "pkg", PkgPath: "/tmp/a'b.pkg", TargetAppPath: "/Applications/BB远控.app", AppPID: 123, ConsoleUID: 501, ConsoleHome: "/Users/example", NeedsAdmin: true, LogPath: filepath.Join(d, "update.log")}
	scripts := []string{buildDarwinSelfUpdateScript(plan, d), buildDarwinUpdateBootstrap(worker, d, filepath.Join(d, "launch.log"), "com.beyondbridge.remote.test")}
	for i, script := range scripts {
		path := filepath.Join(d, strconv.Itoa(i)+".sh")
		if e := os.WriteFile(path, []byte(script), 0755); e != nil {
			t.Fatal(e)
		}
		if out, e := exec.Command("/bin/bash", "-n", path).CombinedOutput(); e != nil {
			t.Fatalf("invalid generated shell: %v %s", e, out)
		}
	}
}
