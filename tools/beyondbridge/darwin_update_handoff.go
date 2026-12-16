package main

import (
	"context"
	"encoding/base64"
	"encoding/xml"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

const darwinUpdateReadyFile = "worker-ready"
const darwinUpdateAckFile = "worker-ack"
const darwinUpdateAbortFile = "worker-abort"
const darwinUpdateFailedFile = "worker-failed"

// Wait until the worker has staged the payload and reported its real uid.
// Only then acknowledge the handoff so the worker may stop the GUI/services.
func waitDarwinUpdateHandoff(ctx context.Context, dir string, requireRoot bool, logs ...string) error {
	fail := func(reason string) error {
		_ = os.WriteFile(filepath.Join(dir, darwinUpdateAbortFile), []byte("abort\n"), 0600)
		for _, path := range logs {
			if raw, err := os.ReadFile(path); err == nil && len(raw) > 0 {
				if len(raw) > 2048 {
					raw = raw[len(raw)-2048:]
				}
				reason += "\n" + strings.TrimSpace(string(raw))
				break
			}
		}
		return fmt.Errorf("%s（应用未退出；日志保留在 %s）", reason, dir)
	}
	ticker := time.NewTicker(25 * time.Millisecond)
	defer ticker.Stop()
	for {
		if ctx.Err() != nil {
			return fail("等待安装进程启动超时")
		}
		if raw, err := os.ReadFile(filepath.Join(dir, darwinUpdateFailedFile)); err == nil {
			return fail("安装进程启动失败：" + strings.TrimSpace(string(raw)))
		}
		if raw, err := os.ReadFile(filepath.Join(dir, darwinUpdateReadyFile)); err == nil {
			uid, parseErr := strconv.Atoi(strings.TrimSpace(string(raw)))
			if parseErr != nil || uid < 0 {
				return fail("安装进程返回了无效的启动确认")
			}
			if requireRoot && uid != 0 {
				return fail("安装进程未取得管理员权限")
			}
			if err := os.WriteFile(filepath.Join(dir, darwinUpdateAckFile), []byte("ok\n"), 0600); err != nil {
				return fail("无法确认安装交接：" + err.Error())
			}
			return nil
		}
		select {
		case <-ctx.Done():
			return fail("等待安装进程启动超时")
		case <-ticker.C:
		}
	}
}

// launchd owns the root worker; the wrapper removes its one-shot job on every exit.
// A launch-time shell error is preserved instead of being discarded by nohup.
func buildDarwinUpdateBootstrap(scriptPath, workDir, logPath, label string) string {
	failed := shellSingleQuote(filepath.Join(workDir, darwinUpdateFailedFile))
	wrapper := fmt.Sprintf(`umask 022
/bin/bash %s
code=$?
if [ "$code" -ne 0 ] && [ ! -f %s ]; then /usr/bin/printf '%%s\n' "$code" > %s; fi
/bin/launchctl bootout %s >/dev/null 2>&1 || true
exit "$code"
`, shellSingleQuote(scriptPath), failed, failed, shellSingleQuote("system/"+label))
	escape := func(value string) string {
		var out strings.Builder
		_ = xml.EscapeText(&out, []byte(value))
		return out.String()
	}
	wrapperPath := filepath.Join(workDir, "installer-wrapper.sh")
	plist := fmt.Sprintf(`<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>Label</key><string>%s</string>
<key>ProgramArguments</key><array><string>/bin/bash</string><string>%s</string></array>
<key>UserName</key><string>root</string>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><false/>
<key>ProcessType</key><string>Background</string>
<key>StandardOutPath</key><string>%s</string>
<key>StandardErrorPath</key><string>%s</string>
</dict></plist>
`, escape(label), escape(wrapperPath), escape(logPath), escape(logPath))
	path := shellSingleQuote(filepath.Join(workDir, "installer-job.plist"))
	encoded := shellSingleQuote(base64.StdEncoding.EncodeToString([]byte(plist)))
	wrapperEncoded := shellSingleQuote(base64.StdEncoding.EncodeToString([]byte(wrapper)))
	return fmt.Sprintf("#!/bin/bash\nset -euo pipefail\n/usr/bin/printf '%%s' %s | /usr/bin/base64 -D > %s\n/usr/bin/printf '%%s' %s | /usr/bin/base64 -D > %s\n/usr/sbin/chown root:wheel %s %s\n/bin/chmod 644 %s %s\nexec /bin/launchctl bootstrap system %s\n", wrapperEncoded, shellSingleQuote(wrapperPath), encoded, path, path, shellSingleQuote(wrapperPath), path, shellSingleQuote(wrapperPath), path)
}

func shellSingleQuote(s string) string {
	return "'" + strings.ReplaceAll(s, "'", `'\''`) + "'"
}
