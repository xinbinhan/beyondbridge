#!/usr/bin/env bash
set -euo pipefail

# Build, version-stamp, sign, and package BB远控.app into macOS release artifacts
# (.dmg, -portable.zip, and optional .tar.gz) matching tools/ci/build-manifest.mjs.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

ARCH="arm64"
SEMVER="0.1.9"
ARTIFACT_TAG=""
OUT_DIR="${REPO_ROOT}/dist"
FORMATS="dmg,pkg,zip"
P12_PATH=""
IDENTITY="${APPLE_CODESIGN_IDENTITY:-}"
EXPECTED_SHA1="${BEYONDBRIDGE_MACOS_CERT_SHA1:-}"
REQUIRE_CERT=0
PREBUILT_BIN_DIR=""

usage() {
  cat << 'EOF'
Usage: package-macos-release.sh [options]

Options:
  --arch <arm64|amd64>       Target macOS architecture (default: arm64)
  --version <semver>         Semantic version e.g. 0.2.0 (default: 0.1.9)
  --tag <artifact_tag>       Filename version tag (default: v<version>)
  --out-dir <dir>            Output directory (default: dist)
  --formats <list>           Comma-separated: dmg,pkg,zip,tar (default: dmg,pkg,zip)
  --prebuilt-bin-dir <dir>   Optional dir with beyondbridge, beyondbridge-service, beyondbridge-streamer, beyondbridge-viewer
  --p12 <file>               Optional .p12 file (otherwise reads BEYONDBRIDGE_MACOS_P12_BASE64 env)
  --identity <name|sha1>     Optional Keychain identity
  --expected-sha1 <hex>      Optional expected cert SHA-1
  --require-cert             Fail if no persistent signing certificate is configured
  -h, --help                 Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --arch) ARCH="$2"; shift 2 ;;
    --version) SEMVER="$2"; shift 2 ;;
    --tag) ARTIFACT_TAG="$2"; shift 2 ;;
    --out-dir) OUT_DIR="$2"; shift 2 ;;
    --formats) FORMATS="$2"; shift 2 ;;
    --prebuilt-bin-dir) PREBUILT_BIN_DIR="$2"; shift 2 ;;
    --p12) P12_PATH="$2"; shift 2 ;;
    --identity) IDENTITY="$2"; shift 2 ;;
    --expected-sha1) EXPECTED_SHA1="$2"; shift 2 ;;
    --require-cert) REQUIRE_CERT=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

CLEAN_SEMVER="${SEMVER#v}"
CLEAN_SEMVER="${CLEAN_SEMVER#darwin-v}"
if [[ -z "$ARTIFACT_TAG" ]]; then
  ARTIFACT_TAG="v${CLEAN_SEMVER}"
fi

SWIFT_ARCH="$ARCH"
GO_ARCH="$ARCH"
if [[ "$ARCH" == "x86_64" || "$ARCH" == "amd64" ]]; then
  ARCH="amd64"
  GO_ARCH="amd64"
  SWIFT_ARCH="x86_64"
elif [[ "$ARCH" == "arm64" ]]; then
  GO_ARCH="arm64"
  SWIFT_ARCH="arm64"
else
  echo "ERROR: unsupported arch: $ARCH (expected arm64 or amd64)" >&2
  exit 2
fi

# Keep the SDK used by the runner separate from the supported runtime.
export MACOSX_DEPLOYMENT_TARGET=13.0
export CGO_CFLAGS="${CGO_CFLAGS:-} -mmacosx-version-min=13.0"
export CGO_CXXFLAGS="${CGO_CXXFLAGS:-} -mmacosx-version-min=13.0"
export CGO_LDFLAGS="${CGO_LDFLAGS:-} -mmacosx-version-min=13.0"

STAGE_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/beyondbridge-mac-pkg-XXXXXX")"
cleanup() {
  rm -rf "$STAGE_ROOT"
}
trap cleanup EXIT

APP_STAGE="${STAGE_ROOT}/bundle"
APP_DIR="${APP_STAGE}/BB远控.app"
MACOS_DIR="${APP_DIR}/Contents/MacOS"
HELPERS_DIR="${APP_DIR}/Contents/Helpers"
RES_DIR="${APP_DIR}/Contents/Resources"
mkdir -p "$MACOS_DIR" "$HELPERS_DIR" "$RES_DIR/zh_CN.lproj" "$RES_DIR/en.lproj" "$OUT_DIR"

VERSION_TAG="v${CLEAN_SEMVER}"
GO_LDFLAGS="-s -w -X com.beyondbridge/beyondbridge-tunnel.AppVersion=${VERSION_TAG} -X main.appVersion=${VERSION_TAG}"

if [[ -n "$PREBUILT_BIN_DIR" ]]; then
  cp "${PREBUILT_BIN_DIR}/beyondbridge" "${MACOS_DIR}/beyondbridge"
  cp "${PREBUILT_BIN_DIR}/beyondbridge-service" "${MACOS_DIR}/beyondbridge-service"
  cp "${PREBUILT_BIN_DIR}/beyondbridge-streamer" "${HELPERS_DIR}/beyondbridge-streamer"
  if [[ -f "${PREBUILT_BIN_DIR}/beyondbridge-viewer" ]]; then
    cp "${PREBUILT_BIN_DIR}/beyondbridge-viewer" "${HELPERS_DIR}/beyondbridge-viewer"
  fi
else
  echo "[pkg] Building beyondbridge-service (darwin/${GO_ARCH} ${VERSION_TAG})..."
  (
    cd "${REPO_ROOT}/tools/beyondbridge-service"
    CGO_ENABLED=0 GOOS=darwin GOARCH="$GO_ARCH" go build -ldflags="$GO_LDFLAGS" -o "${MACOS_DIR}/beyondbridge-service" ./cmd/beyondbridge-service
  )

  echo "[pkg] Building beyondbridge-streamer & beyondbridge-viewer (darwin/${SWIFT_ARCH})..."
  (
    cd "${REPO_ROOT}/tools/beyondbridge-streamer-macos"
    swift build -c release --arch "$SWIFT_ARCH"
    BIN_DIR="$(swift build -c release --arch "$SWIFT_ARCH" --show-bin-path)"
    cp "${BIN_DIR}/beyondbridge-streamer" "${HELPERS_DIR}/beyondbridge-streamer"
    cp "${BIN_DIR}/beyondbridge-viewer" "${HELPERS_DIR}/beyondbridge-viewer"
  )

  echo "[pkg] Building beyondbridge desktop app (darwin/${GO_ARCH} ${VERSION_TAG})..."
  (
    cd "${REPO_ROOT}/tools/beyondbridge"
    CGO_ENABLED=1 GOOS=darwin GOARCH="$GO_ARCH" go build -tags desktop,production -ldflags="$GO_LDFLAGS" -o "${MACOS_DIR}/beyondbridge" .
  )
fi

chmod +x "${MACOS_DIR}/beyondbridge" "${MACOS_DIR}/beyondbridge-service" "${HELPERS_DIR}/beyondbridge-streamer"
# Fail packaging if the actual shipped input injector loses its pre-login marker.
/usr/bin/otool -l "${HELPERS_DIR}/beyondbridge-streamer" | /usr/bin/awk '
  $1 == "sectname" && $2 == "__cgpreloginapp" { found = 1 }
  END { if (!found) { print "ERROR: streamer lacks __CGPreLoginApp section" > "/dev/stderr"; exit 1 } }
'

if [[ -f "${HELPERS_DIR}/beyondbridge-viewer" ]]; then
  chmod +x "${HELPERS_DIR}/beyondbridge-viewer"
fi
cp "${REPO_ROOT}/tools/beyondbridge/assets/appicon.icns" "${RES_DIR}/appicon.icns"
cp "${REPO_ROOT}/tools/beyondbridge-streamer-macos/Support/viewericon.icns" "${RES_DIR}/viewericon.icns"
cp "${REPO_ROOT}/tools/diagnostics/macos-prelogin-report.sh" "${RES_DIR}/prelogin-report.sh"

cat > "${RES_DIR}/zh_CN.lproj/InfoPlist.strings" << 'EOF'
CFBundleName = "BB远控";
CFBundleDisplayName = "BB远控";
EOF
cat > "${RES_DIR}/en.lproj/InfoPlist.strings" << 'EOF'
CFBundleName = "Beyond Bridge";
CFBundleDisplayName = "Beyond Bridge";
EOF

cat > "${APP_DIR}/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh_CN</string>
  <key>CFBundleDisplayName</key>
  <string>BB远控</string>
  <key>CFBundleExecutable</key>
  <string>beyondbridge</string>
  <key>CFBundleIconFile</key>
  <string>appicon</string>
  <key>CFBundleIdentifier</key>
  <string>com.beyondbridge.remote.desktop</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>BB远控</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${CLEAN_SEMVER}</string>
  <key>CFBundleVersion</key>
  <string>${CLEAN_SEMVER}</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
  <key>NSScreenCaptureUsageDescription</key>
  <string>BB远控 需要屏幕录制权限以便远控端实时查看桌面画面并捕获系统音频。</string>
</dict>
</plist>
EOF

python3 "${REPO_ROOT}/tools/ci/verify-macos-deployment-target.py" --app "$APP_DIR" --arch "$ARCH" --maximum 13.0

SIGN_ARGS=(--app "$APP_DIR")
[[ -n "$P12_PATH" ]] && SIGN_ARGS+=(--p12 "$P12_PATH")
[[ -n "$IDENTITY" ]] && SIGN_ARGS+=(--identity "$IDENTITY")
[[ -n "$EXPECTED_SHA1" ]] && SIGN_ARGS+=(--expected-sha1 "$EXPECTED_SHA1")
[[ "$REQUIRE_CERT" -eq 1 ]] && SIGN_ARGS+=(--require-cert)

"${SCRIPT_DIR}/sign-macos-app.sh" "${SIGN_ARGS[@]}"
/usr/bin/codesign --verify --deep --strict "$APP_DIR"
if [[ ! -d "${APP_DIR}/Contents/_CodeSignature" ]]; then
  echo "ERROR: signed bundle is missing Contents/_CodeSignature: ${APP_DIR}" >&2
  exit 1
fi

if [[ ",${FORMATS}," == *",zip,"* ]]; then
  ZIP_OUT="${OUT_DIR}/beyondbridge-${ARTIFACT_TAG}-darwin-${ARCH}-portable.zip"
  rm -f "$ZIP_OUT"
  /usr/bin/ditto -c -k --norsrc --keepParent "$APP_DIR" "$ZIP_OUT"
  echo "[pkg] Created portable zip: ${ZIP_OUT}"
fi

if [[ ",${FORMATS}," == *",dmg,"* ]]; then
  DMG_STAGE="${STAGE_ROOT}/dmg-src"
  mkdir -p "$DMG_STAGE"
  /usr/bin/ditto "$APP_DIR" "${DMG_STAGE}/BB远控.app"
  ln -s /Applications "${DMG_STAGE}/Applications"
  DMG_OUT="${OUT_DIR}/beyondbridge-${ARTIFACT_TAG}-darwin-${ARCH}.dmg"
  rm -f "$DMG_OUT"
  /usr/bin/hdiutil create -volname "BB远控" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG_OUT" >/dev/null
  echo "[pkg] Created disk image: ${DMG_OUT}"
fi

if [[ ",${FORMATS}," == *",pkg,"* ]]; then
  PKG_STAGE="${STAGE_ROOT}/pkg"
  PKG_ROOT="${PKG_STAGE}/root"
  PKG_SCRIPTS="${PKG_STAGE}/scripts"
  mkdir -p "$PKG_ROOT" "$PKG_SCRIPTS"
  /usr/bin/ditto "$APP_DIR" "${PKG_ROOT}/BB远控.app"

  COMP_PLIST="${PKG_STAGE}/components.plist"
  /usr/bin/pkgbuild --analyze --root "$PKG_ROOT" "$COMP_PLIST" >/dev/null
  /usr/libexec/PlistBuddy -c "Set :0:BundleIsRelocatable false" "$COMP_PLIST" >/dev/null 2>&1 || true
  # The product deliberately changed its bundle identifier. Allow replacing the
  # old bundle at the same path instead of Installer creating a .localized copy.
  /usr/libexec/PlistBuddy -c "Set :0:BundleHasStrictIdentifier false" "$COMP_PLIST" || /usr/libexec/PlistBuddy -c "Add :0:BundleHasStrictIdentifier bool false" "$COMP_PLIST"
  /usr/libexec/PlistBuddy -c "Set :0:BundleOverwriteAction upgrade" "$COMP_PLIST" >/dev/null 2>&1 || true

  cat > "${PKG_SCRIPTS}/preinstall" << 'EOF'
#!/bin/bash
set -u
if [ "${BEYONDBRIDGE_PKG_FROM_SELF_UPDATER:-0}" = "1" ]; then
  exit 0
fi

STATE_FILE="/var/run/beyondbridge-pkg-state.env"
rm -f "$STATE_FILE"

CONSOLE_USER="$(/usr/bin/stat -f '%Su' /dev/console 2>/dev/null || echo "")"
CONSOLE_UID=""
CONSOLE_HOME=""
if [ -n "$CONSOLE_USER" ] && [ "$CONSOLE_USER" != "root" ] && [ "$CONSOLE_USER" != "loginwindow" ]; then
  CONSOLE_UID="$(/usr/bin/id -u "$CONSOLE_USER" 2>/dev/null || echo "")"
  CONSOLE_HOME="$(/usr/bin/dscl . -read "/Users/$CONSOLE_USER" NFSHomeDirectory 2>/dev/null | /usr/bin/awk '{print $2}' || echo "/Users/$CONSOLE_USER")"
fi

SYS_DAEMON_PLIST="/Library/LaunchDaemons/com.beyondbridge.remote.service.plist"
SYS_SVC_BIN="/Library/Application Support/beyondbridge/bin/beyondbridge-service"
USER_SVC_PLIST=""
if [ -n "$CONSOLE_HOME" ]; then
  USER_SVC_PLIST="$CONSOLE_HOME/Library/LaunchAgents/com.beyondbridge.remote.service.plist"
fi

WAS_INSTALLED=0
if [ -f "/Library/LaunchDaemons/com.ldq.remote.service.plist" ] || { [ -n "$CONSOLE_HOME" ] && [ -f "$CONSOLE_HOME/Library/LaunchAgents/com.ldq.remote.service.plist" ]; }; then
  WAS_INSTALLED=1
fi
if [ -f "$SYS_DAEMON_PLIST" ] || { [ -n "$USER_SVC_PLIST" ] && [ -f "$USER_SVC_PLIST" ]; }; then
  WAS_INSTALLED=1
fi
WAS_RUNNING=0
if /usr/bin/pgrep -x "ldq-remote-service" >/dev/null 2>&1; then WAS_RUNNING=1; fi
if /bin/launchctl print "system/com.beyondbridge.remote.service" 2>/dev/null | /usr/bin/grep -q "state = running"; then
  WAS_RUNNING=1
fi
if [ -n "$CONSOLE_UID" ] && /bin/launchctl print "gui/$CONSOLE_UID/com.beyondbridge.remote.service" 2>/dev/null | /usr/bin/grep -q "state = running"; then
  WAS_RUNNING=1
fi
if /usr/bin/pgrep -x "beyondbridge-service" >/dev/null 2>&1; then
  WAS_RUNNING=1
fi

{
  printf 'WAS_INSTALLED=%s\n' "$WAS_INSTALLED"
  printf 'WAS_RUNNING=%s\n' "$WAS_RUNNING"
  printf 'CONSOLE_UID=%s\n' "$CONSOLE_UID"
  printf 'CONSOLE_HOME=%s\n' "$CONSOLE_HOME"
} > "$STATE_FILE"
chmod 600 "$STATE_FILE"

# Retire old launchd identities before copying the replacement app. Keep the
# old plists/configuration as a rollback copy, never run both daemons together.
LEGACY_PLIST_BACKUP="/Library/Application Support/beyondbridge/migration-backup"
for LABEL in com.ldq.remote.service com.ldq.remote.agent com.ldq.remote.loginagent com.ldq.remote.desktop; do
  /bin/launchctl bootout "system/$LABEL" >/dev/null 2>&1 || true
  /bin/launchctl bootout "loginwindow/$LABEL" >/dev/null 2>&1 || true
  if [ -n "$CONSOLE_UID" ]; then /bin/launchctl bootout "gui/$CONSOLE_UID/$LABEL" >/dev/null 2>&1 || true; fi
  for PLIST in "/Library/LaunchDaemons/$LABEL.plist" "/Library/LaunchAgents/$LABEL.plist" "$CONSOLE_HOME/Library/LaunchAgents/$LABEL.plist"; do
    if [ -f "$PLIST" ] && [ ! -L "$PLIST" ]; then
      /bin/mkdir -p "$LEGACY_PLIST_BACKUP"
      /bin/chmod 700 "$LEGACY_PLIST_BACKUP"
      /bin/cp -p "$PLIST" "$LEGACY_PLIST_BACKUP/$(/usr/bin/basename "$(/usr/bin/dirname "$PLIST")")-$LABEL.plist"
      # Keep the original launchd file until replacement is confirmed installed.
    fi
  done
done
for OLD_PROCESS in ldq-remote ldq-remote-service ldq-remote-streamer ldq-remote-viewer; do
  /usr/bin/pkill -TERM -x "$OLD_PROCESS" >/dev/null 2>&1 || true
done
/bin/sleep 9
for OLD_PROCESS in ldq-remote ldq-remote-service ldq-remote-streamer ldq-remote-viewer; do
  /usr/bin/pkill -KILL -x "$OLD_PROCESS" >/dev/null 2>&1 || true
done

OLD_SVC_BIN=""
if [ -x "$SYS_SVC_BIN" ]; then
  OLD_SVC_BIN="$SYS_SVC_BIN"
elif [ -x "/Applications/BB远控.app/Contents/MacOS/beyondbridge-service" ]; then
  OLD_SVC_BIN="/Applications/BB远控.app/Contents/MacOS/beyondbridge-service"
elif [ -x "/Applications/LDQ远程.app/Contents/MacOS/beyondbridge-service" ]; then
  OLD_SVC_BIN="/Applications/LDQ远程.app/Contents/MacOS/beyondbridge-service"
fi

if [ "$WAS_RUNNING" = "1" ] && [ -n "$OLD_SVC_BIN" ]; then
  "$OLD_SVC_BIN" service notify-updating >/dev/null 2>&1 || true
  /bin/sleep 0.35
fi

if [ -n "$CONSOLE_UID" ]; then
  /bin/launchctl bootout "gui/$CONSOLE_UID/com.beyondbridge.remote.agent" >/dev/null 2>&1 || true
  /bin/launchctl bootout "gui/$CONSOLE_UID/com.beyondbridge.remote.service" >/dev/null 2>&1 || true
  /bin/launchctl bootout "gui/$CONSOLE_UID/com.beyondbridge.remote.desktop" >/dev/null 2>&1 || true
fi
/bin/launchctl bootout "loginwindow/com.beyondbridge.remote.agent" >/dev/null 2>&1 || true
/bin/launchctl bootout "system/com.beyondbridge.remote.agent" >/dev/null 2>&1 || true
/bin/launchctl bootout "system/com.beyondbridge.remote.service" >/dev/null 2>&1 || true

/usr/bin/pkill -TERM -x "beyondbridge" >/dev/null 2>&1 || true
/usr/bin/pkill -TERM -x "beyondbridge-viewer" >/dev/null 2>&1 || true
/usr/bin/pkill -TERM -x "beyondbridge-streamer" >/dev/null 2>&1 || true
/usr/bin/pkill -TERM -x "beyondbridge-service" >/dev/null 2>&1 || true
/bin/sleep 0.5
/usr/bin/pkill -KILL -x "beyondbridge" >/dev/null 2>&1 || true
/usr/bin/pkill -KILL -x "beyondbridge-viewer" >/dev/null 2>&1 || true
/usr/bin/pkill -KILL -x "beyondbridge-streamer" >/dev/null 2>&1 || true
/usr/bin/pkill -KILL -x "beyondbridge-service" >/dev/null 2>&1 || true

# Keep the existing bundle through payload installation. Removing an upgrade
# target here can interfere with Installer's bundle replacement transaction.
exit 0
EOF

  cat > "${PKG_SCRIPTS}/postinstall" << 'EOF'
#!/bin/bash
set -u
TARGET_APP="/Applications/BB远控.app"
if [ ! -x "$TARGET_APP/Contents/MacOS/beyondbridge-service" ]; then
  RELOCATED_APP="/Applications/BB远控.localized/BB远控.app"
  if [ -x "$RELOCATED_APP/Contents/MacOS/beyondbridge-service" ] && [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$RELOCATED_APP/Contents/Info.plist" 2>/dev/null)" = "com.beyondbridge.remote.desktop" ]; then
    TARGET_APP="$RELOCATED_APP"
  fi
fi
/usr/bin/install -d -o root -g admin -m 751 "/Library/Logs/beyondbridge"
INSTALL_LOG="/Library/Logs/beyondbridge/installer.log"
/usr/bin/touch "$INSTALL_LOG"
/usr/sbin/chown root:admin "$INSTALL_LOG"
/bin/chmod 640 "$INSTALL_LOG"
if [ ! -x "$TARGET_APP/Contents/MacOS/beyondbridge" ] || [ ! -x "$TARGET_APP/Contents/MacOS/beyondbridge-service" ]; then
  echo "Beyond Bridge installation incomplete: expected desktop/service executable missing in $TARGET_APP" | /usr/bin/tee -a "$INSTALL_LOG" >&2
  exit 1
fi
/usr/bin/xattr -dr com.apple.quarantine "$TARGET_APP" >/dev/null 2>&1 || true
/bin/chmod +x "$TARGET_APP/Contents/MacOS/"* >/dev/null 2>&1 || true
if [ -d "$TARGET_APP/Contents/Helpers" ]; then
  /bin/chmod +x "$TARGET_APP/Contents/Helpers/"* >/dev/null 2>&1 || true
fi
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$TARGET_APP" >/dev/null 2>&1 || true

if [ "${BEYONDBRIDGE_PKG_FROM_SELF_UPDATER:-0}" = "1" ]; then
  exit 0
fi

WAS_INSTALLED=0
WAS_RUNNING=0
CONSOLE_UID=""
CONSOLE_HOME=""
STATE_FILE="/var/run/beyondbridge-pkg-state.env"
if [ -f "$STATE_FILE" ]; then
  # shellcheck disable=SC1090
  . "$STATE_FILE"
  rm -f "$STATE_FILE"
else
  CONSOLE_USER="$(/usr/bin/stat -f '%Su' /dev/console 2>/dev/null || echo "")"
  if [ -n "$CONSOLE_USER" ] && [ "$CONSOLE_USER" != "root" ] && [ "$CONSOLE_USER" != "loginwindow" ]; then
    CONSOLE_UID="$(/usr/bin/id -u "$CONSOLE_USER" 2>/dev/null || echo "")"
    CONSOLE_HOME="$(/usr/bin/dscl . -read "/Users/$CONSOLE_USER" NFSHomeDirectory 2>/dev/null | /usr/bin/awk '{print $2}' || echo "/Users/$CONSOLE_USER")"
  fi
  [ -f "/Library/LaunchDaemons/com.beyondbridge.remote.service.plist" ] && WAS_INSTALLED=1
  [ "$WAS_INSTALLED" = "1" ] && WAS_RUNNING=1
fi

RESTORE_STREAMER=""
if [ -x "$TARGET_APP/Contents/Helpers/beyondbridge-streamer" ]; then
  RESTORE_STREAMER="$TARGET_APP/Contents/Helpers/beyondbridge-streamer"
elif [ -x "$TARGET_APP/Contents/MacOS/beyondbridge-streamer" ]; then
  RESTORE_STREAMER="$TARGET_APP/Contents/MacOS/beyondbridge-streamer"
fi
if [ -n "$CONSOLE_UID" ] && [ -n "$RESTORE_STREAMER" ]; then
  if [ -n "$CONSOLE_HOME" ]; then
    /bin/launchctl asuser "$CONSOLE_UID" /usr/bin/env -u TMPDIR HOME="$CONSOLE_HOME" "$RESTORE_STREAMER" --restore-displays --restore-audio >/dev/null 2>&1 || true
  else
    /bin/launchctl asuser "$CONSOLE_UID" /usr/bin/env -u TMPDIR "$RESTORE_STREAMER" --restore-displays --restore-audio >/dev/null 2>&1 || true
  fi
fi

# The first migration removes old launchd labels in preinstall. A retried or
# interrupted installation must also recover from the persisted old config,
# even when the transient preinstall state file is missing or says uninstalled.
if [ -f "/Library/Application Support/ldq-remote/service_config.json" ] || [ -f "/Library/Application Support/beyondbridge/service_config.json" ]; then
  WAS_INSTALLED=1
fi
if [ "$WAS_INSTALLED" = "1" ] && [ -x "$TARGET_APP/Contents/MacOS/beyondbridge-service" ]; then
  START_FLAG="false"
  [ "$WAS_RUNNING" = "1" ] && START_FLAG="true"
  /usr/bin/install -d -o root -g admin -m 751 "/Library/Logs/beyondbridge"
  INSTALL_LOG="/Library/Logs/beyondbridge/installer.log"
  /usr/bin/touch "$INSTALL_LOG"
  /usr/sbin/chown root:admin "$INSTALL_LOG"
  /bin/chmod 640 "$INSTALL_LOG"
  if /usr/bin/env -u TMPDIR "$TARGET_APP/Contents/MacOS/beyondbridge-service" service sync-installed -notify-updating=false -start="$START_FLAG" >>"$INSTALL_LOG" 2>&1; then
    # An updater from the old package resumes after installer exits. Forward its
    # service command to the new binary so it cannot recreate the old daemon.
    LEGACY_SERVICE="/Library/Application Support/ldq-remote/bin/ldq-remote-service"
    if [ -f "$LEGACY_SERVICE" ] && [ ! -L "$LEGACY_SERVICE" ]; then
      MIGRATION_BACKUP="/Library/Application Support/beyondbridge/migration-backup"
      /usr/bin/install -d -o root -g wheel -m 700 "$MIGRATION_BACKUP"
      if [ ! -f "$MIGRATION_BACKUP/ldq-remote-service" ]; then
        /bin/cp -p "$LEGACY_SERVICE" "$MIGRATION_BACKUP/ldq-remote-service"
      fi
      printf '#!/bin/sh\nexec "%s/Contents/MacOS/beyondbridge-service" "$@"\n' "$TARGET_APP" > "$LEGACY_SERVICE"
      /usr/sbin/chown root:wheel "$LEGACY_SERVICE"
      /bin/chmod 755 "$LEGACY_SERVICE"
    fi
    for LABEL in com.ldq.remote.service com.ldq.remote.agent com.ldq.remote.loginagent com.ldq.remote.desktop; do
      for PLIST in "/Library/LaunchDaemons/$LABEL.plist" "/Library/LaunchAgents/$LABEL.plist" "$CONSOLE_HOME/Library/LaunchAgents/$LABEL.plist"; do
        if [ -f "$PLIST" ] && [ ! -L "$PLIST" ]; then /bin/rm -f "$PLIST"; fi
      done
    done
    # Retire the relocated test bundle only after the canonical replacement and
    # service are working, so Dock cannot reopen the previous migration build.
    OLD_RELOCATED_APP="/Applications/BB远控.localized/BB远控.app"
    if [ "$TARGET_APP" = "/Applications/BB远控.app" ] && [ -d "$OLD_RELOCATED_APP" ] && [ ! -L "$OLD_RELOCATED_APP" ] && [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$OLD_RELOCATED_APP/Contents/Info.plist" 2>/dev/null)" = "com.beyondbridge.remote.desktop" ]; then
      ARCHIVE_DIR="/Library/Application Support/beyondbridge/migration-backup"
      /usr/bin/install -d -o root -g wheel -m 700 "$ARCHIVE_DIR"
      /bin/mv "$OLD_RELOCATED_APP" "$ARCHIVE_DIR/relocated-app-$(/bin/date +%Y%m%d%H%M%S)-$$.app"
      /bin/rmdir "/Applications/BB远控.localized" >/dev/null 2>&1 || true
    fi
    # Only remove the old bundle after its service paths were migrated successfully.
    /bin/rm -rf "/Applications/LDQ远程.app"
  else
    echo "Beyond Bridge service migration failed; original configuration retained. See $INSTALL_LOG" >&2
    exit 1
  fi
fi

if [ -n "$CONSOLE_UID" ]; then
  DOCK_TMP="/tmp/beyondbridge-dock-$$.plist"
  if /bin/launchctl asuser "$CONSOLE_UID" /usr/bin/defaults export com.apple.dock "$DOCK_TMP" >/dev/null 2>&1; then
    BEYONDBRIDGE_RECENT_MATCHES=()
    DOCK_IDX=0
    while /usr/libexec/PlistBuddy -c "Print :recent-apps:${DOCK_IDX}" "$DOCK_TMP" >/dev/null 2>&1; do
      BID="$(/usr/libexec/PlistBuddy -c "Print :recent-apps:${DOCK_IDX}:tile-data:bundle-identifier" "$DOCK_TMP" 2>/dev/null || echo "")"
      LBL="$(/usr/libexec/PlistBuddy -c "Print :recent-apps:${DOCK_IDX}:tile-data:file-label" "$DOCK_TMP" 2>/dev/null || echo "")"
      if [ "$BID" = "com.beyondbridge.remote.desktop" ] || [ "$LBL" = "BB远控" ]; then
        BEYONDBRIDGE_RECENT_MATCHES+=("$DOCK_IDX")
      fi
      DOCK_IDX=$((DOCK_IDX + 1))
    done
    BEYONDBRIDGE_PERSIST_MATCH=0
    P_IDX=0
    while /usr/libexec/PlistBuddy -c "Print :persistent-apps:${P_IDX}" "$DOCK_TMP" >/dev/null 2>&1; do
      PBID="$(/usr/libexec/PlistBuddy -c "Print :persistent-apps:${P_IDX}:tile-data:bundle-identifier" "$DOCK_TMP" 2>/dev/null || echo "")"
      PLBL="$(/usr/libexec/PlistBuddy -c "Print :persistent-apps:${P_IDX}:tile-data:file-label" "$DOCK_TMP" 2>/dev/null || echo "")"
      if [ "$PBID" = "com.beyondbridge.remote.desktop" ] || [ "$PLBL" = "BB远控" ]; then
        BEYONDBRIDGE_PERSIST_MATCH=1
        break
      fi
      P_IDX=$((P_IDX + 1))
    done
    if [ "${#BEYONDBRIDGE_RECENT_MATCHES[@]}" -gt 1 ]; then
      K=$((${#BEYONDBRIDGE_RECENT_MATCHES[@]} - 1))
      while [ "$K" -ge 1 ]; do
        /usr/libexec/PlistBuddy -c "Delete :recent-apps:${BEYONDBRIDGE_RECENT_MATCHES[$K]}" "$DOCK_TMP" >/dev/null 2>&1 || true
        K=$((K - 1))
      done
      /bin/launchctl asuser "$CONSOLE_UID" /usr/bin/defaults import com.apple.dock "$DOCK_TMP" >/dev/null 2>&1 || true
    fi
    # Restart Dock whenever an existing Dock tile was kept across rm -rf overwrite so stale bookmarks re-resolve cleanly.
    if [ "${#BEYONDBRIDGE_RECENT_MATCHES[@]}" -ge 1 ] || [ "$BEYONDBRIDGE_PERSIST_MATCH" = "1" ]; then
      /bin/launchctl asuser "$CONSOLE_UID" /usr/bin/killall Dock >/dev/null 2>&1 || true
      /bin/sleep 0.3
    fi
    rm -f "$DOCK_TMP"
  fi
  if [ "$WAS_RUNNING" = "1" ]; then
    /bin/launchctl asuser "$CONSOLE_UID" /usr/bin/sudo -H -u "#$CONSOLE_UID" /usr/bin/env -u TMPDIR /usr/bin/open "$TARGET_APP" --args -minimized >/dev/null 2>&1 || true
  else
    /bin/launchctl asuser "$CONSOLE_UID" /usr/bin/sudo -H -u "#$CONSOLE_UID" /usr/bin/env -u TMPDIR /usr/bin/open "$TARGET_APP" >/dev/null 2>&1 || true
  fi
fi
exit 0
EOF

  chmod 755 "${PKG_SCRIPTS}/preinstall" "${PKG_SCRIPTS}/postinstall"

  COMPONENT_PKG="${PKG_STAGE}/component.pkg"
  /usr/bin/pkgbuild \
    --root "$PKG_ROOT" \
    --component-plist "$COMP_PLIST" \
    --scripts "$PKG_SCRIPTS" \
    --identifier "com.beyondbridge.remote.desktop.pkg" \
    --version "${CLEAN_SEMVER}" \
    --install-location "/Applications" \
    "$COMPONENT_PKG" >/dev/null

  DIST_XML="${PKG_STAGE}/distribution.xml"
  cat > "$DIST_XML" << EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>BB远控 v${CLEAN_SEMVER}</title>
  <options customize="never" require-scripts="false" hostArchitectures="${SWIFT_ARCH}"/>
  <domains enable_anywhere="false" enable_currentUserHome="false" enable_localSystem="true"/>
  <choices-outline>
    <line choice="default">
      <line choice="com.beyondbridge.remote.desktop.pkg"/>
    </line>
  </choices-outline>
  <choice id="default"/>
  <choice id="com.beyondbridge.remote.desktop.pkg" visible="false">
    <pkg-ref id="com.beyondbridge.remote.desktop.pkg"/>
  </choice>
  <pkg-ref id="com.beyondbridge.remote.desktop.pkg" version="${CLEAN_SEMVER}" onConclusion="none">component.pkg</pkg-ref>
</installer-gui-script>
EOF

  PKG_OUT="${OUT_DIR}/beyondbridge-${ARTIFACT_TAG}-darwin-${ARCH}.pkg"
  rm -f "$PKG_OUT"
  /usr/bin/productbuild \
    --distribution "$DIST_XML" \
    --package-path "$PKG_STAGE" \
    "$PKG_OUT" >/dev/null
  echo "[pkg] Created installer pkg: ${PKG_OUT}"
fi

if [[ ",${FORMATS}," == *",tar,"* ]]; then
  TAR_OUT="${OUT_DIR}/beyondbridge-${ARTIFACT_TAG}-darwin-${ARCH}.tar.gz"
  rm -f "$TAR_OUT"
  tar -czf "$TAR_OUT" -C "$APP_STAGE" "BB远控.app"
  echo "[pkg] Created tarball: ${TAR_OUT}"
fi
