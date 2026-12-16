#!/bin/bash
# Read-only: no TCC database access, permission prompts, launchctl changes, or screenshots.
set -u
printf '%s\n' '=== macOS / console ==='
/usr/bin/sw_vers
/usr/bin/stat -f 'consoleUID=%u' /dev/console
printf '%s\n' '=== installed executable identities ==='
for target in "/Applications/BB远控.app/Contents/MacOS/beyondbridge" "/Applications/BB远控.app/Contents/Helpers/beyondbridge-streamer" "/Library/Application Support/beyondbridge/bin/beyondbridge-service" "/Library/Application Support/beyondbridge/bin/beyondbridge-streamer"; do
  [ -f "$target" ] || continue
  printf 'path=%s\n' "$target"
  /usr/bin/codesign -d -r- --verbose=2 "$target" 2>&1 | /usr/bin/grep -E '^(Identifier=|TeamIdentifier=|Authority=|designated)' || true
  /usr/bin/codesign --verify --strict "$target" 2>&1 || true
done
printf '%s\n' '=== pre-login input marker ==='
/usr/bin/otool -l '/Applications/BB远控.app/Contents/Helpers/beyondbridge-streamer' 2>/dev/null | /usr/bin/awk '$1 == "sectname" && $2 == "__cgpreloginapp" { found = 1 } END { print "preloginInputMarker=" (found ? "present" : "missing") }'
printf '%s\n' '=== login agent executable ==='
/usr/libexec/PlistBuddy -c 'Print :ProgramArguments:0' /Library/LaunchAgents/com.beyondbridge.remote.loginagent.plist 2>&1 || true
printf '%s\n' '=== capture process diagnostics (actual launchd session, last 1500 log lines) ==='
if [ -r /Library/Logs/beyondbridge/service.log ]; then
  /usr/bin/tail -n 1500 /Library/Logs/beyondbridge/service.log | /usr/bin/grep -E '\[capture-access\]|\[login-display\]|\[display-config\]|\[vdd\]|\[input-access\]|\[input\]|session-end|capture/encode|starting login wait' | /usr/bin/tail -n 60 || true
else
  printf '%s\n' 'Service log unavailable; run this read-only script with sudo.'
fi
printf '%s\n' '=== TCC attribution (last 15 minutes; macOS may redact private fields) ==='
/usr/bin/log show --last 15m --style compact --info --predicate 'process == "tccd" AND (eventMessage CONTAINS[c] "com.beyondbridge.remote" OR eventMessage CONTAINS[c] "beyondbridge")' 2>/dev/null | /usr/bin/tail -n 60 || true
