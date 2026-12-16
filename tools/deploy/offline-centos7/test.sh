#!/bin/bash
# Isolated fixture tests only; all installer destinations and service commands are mocked.
set -euo pipefail
[[ $(id -u) == 0 ]] || { echo 'Tests require root inside an isolated runner/container'; exit 1; }
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
BB_OFFLINE_SOURCE_ONLY=1 . "$SCRIPT_DIR/install.sh"
TEST_ROOT=$(mktemp -d)
trap 'rm -rf -- "$TEST_ROOT"' EXIT
BIN="$TEST_ROOT/bin/beyondbridge-relay"
CONFIG_DIR="$TEST_ROOT/etc/beyondbridge-relay"
ENV_FILE="$CONFIG_DIR/relay.env"
UNIT="$TEST_ROOT/systemd/beyondbridge-relay.service"
RUNTIME="$TEST_ROOT/run"
LEGACY_CONFIG_DIR="$TEST_ROOT/etc/legacy-relay"
LEGACY_UNIT="$TEST_ROOT/systemd/legacy-relay.service"
LEGACY_BIN="$TEST_ROOT/bin/legacy-relay"
SYSTEMD_MARKER="$RUNTIME/systemd/system"
OS_FILE="$TEST_ROOT/os-release"
SOURCE_BIN="$TEST_ROOT/payload"
TRACE="$TEST_ROOT/commands"
STATE_ACTIVE="$TEST_ROOT/active"
STATE_ENABLED="$TEST_ROOT/enabled"
FW_STATE=0
FW_MULTI=0
FAIL_START=0
FAIL_PERMANENT=0
mkdir -p "$(dirname "$BIN")" "$(dirname "$UNIT")" "$SYSTEMD_MARKER" "$TEST_ROOT/fw"
printf 'ID=centos\nVERSION_ID=7.6.1810\nPRETTY_NAME="CentOS 7.6 fixture"\n' > "$OS_FILE"
cat > "$SOURCE_BIN" <<'EOF'
#!/bin/bash
printf 'Beyond Bridge Service v0.2.12\n'
EOF
chmod 0700 "$SOURCE_BIN"
EXPECTED_SHA=$(sha256sum "$SOURCE_BIN"); EXPECTED_SHA=${EXPECTED_SHA%% *}
cp "$SOURCE_BIN" "$TEST_ROOT/good-payload"
ensure_account() { :; }
restorecon() { :; }
sleep() { :; }
systemctl() {
  printf '%s\n' "$*" >> "$TRACE"
  case "$1" in
    is-active) [[ -f "$STATE_ACTIVE" ]] ;;
    is-enabled) [[ -f "$STATE_ENABLED" ]] ;;
    stop) rm -f "$STATE_ACTIVE" ;;
    start) [[ "$FAIL_START" == 0 ]] || return 1; touch "$STATE_ACTIVE" ;;
    enable) touch "$STATE_ENABLED" ;;
    disable) rm -f "$STATE_ENABLED" ;;
    daemon-reload) : ;;
    *) return 1 ;;
  esac
}
firewall-cmd() {
  local kind=runtime op="" port="" arg zone=public file
  printf 'firewall %s\n' "$*" >> "$TRACE"
  [[ "$FW_STATE" == 1 ]] || return 1
  for arg in "$@"; do
    case "$arg" in
      --state) echo running; return 0 ;;
      --get-active-zones) echo public; echo '  interfaces: eth0'; [[ "$FW_MULTI" == 0 ]] || echo internal; return 0 ;;
      --get-default-zone) echo public; return 0 ;;
      --get-zones) echo 'public internal'; return 0 ;;
      --permanent) kind=permanent ;;
      --zone=*) zone=${arg#*=} ;;
      --query-port=*) op=query; port=${arg#*=} ;;
      --add-port=*) op=add; port=${arg#*=} ;;
      --remove-port=*) op=remove; port=${arg#*=} ;;
      *) return 1 ;;
    esac
  done
  file="$TEST_ROOT/fw/$kind.$zone.${port//\//_}"
  case "$op" in
    query) [[ -f "$file" ]] ;;
    add) [[ "$kind" != permanent || "$FAIL_PERMANENT" == 0 ]] || return 1; touch "$file" ;;
    remove) rm -f "$file" ;;
    *) return 1 ;;
  esac
}

expect_failure() {
  local action=$1 code
  set +e
  (set -e; "$action") > "$TEST_ROOT/failure.log" 2>&1
  code=$?
  set -e
  [[ "$code" != 0 ]] || { echo "Expected failure: $action"; exit 1; }
}
run_install() { preflight; install_node; }

(run_install) > "$TEST_ROOT/install.log" 2>&1
[[ -f "$BIN" && -f "$UNIT" && -f "$STATE_ACTIVE" && -f "$STATE_ENABLED" ]]
[[ $(stat -c %a "$ENV_FILE") == 600 && $(stat -c %a "$CONFIG_DIR") == 700 ]]
token=$(sed -n 's/^BEYONDBRIDGE_RELAY_TOKEN=//p' "$ENV_FILE")
[[ "$token" =~ ^[0-9a-f]{64}$ ]]
! grep -Fq -- "$token" "$TEST_ROOT/install.log"
grep -q '^User=beyondbridge-relay$' "$UNIT"
grep -q -- '-probe-listen 0.0.0.0:34881' "$UNIT"
! grep -q -- '-p2p-only' "$UNIT"
echo 'PASS: default offline install, non-root unit, strong hidden key and private modes'

(run_install) > "$TEST_ROOT/reinstall.log" 2>&1
[[ $(sed -n 's/^BEYONDBRIDGE_RELAY_TOKEN=//p' "$ENV_FILE") == "$token" ]]
echo 'PASS: repeat installation preserves existing key'

printf tampered >> "$SOURCE_BIN"
expect_failure run_install
[[ $(sha256sum "$BIN" | awk '{print $1}') == "$EXPECTED_SHA" && -f "$STATE_ACTIVE" ]]
cp "$TEST_ROOT/good-payload" "$SOURCE_BIN"
echo 'PASS: corrupt payload rejected before changing live service'

cp "$ENV_FILE" "$TEST_ROOT/original-env"
printf 'BEYONDBRIDGE_RELAY_TOKEN=$(touch /tmp/not-executed)\n' > "$ENV_FILE"
expect_failure run_install
grep -q '密钥格式异常' "$TEST_ROOT/failure.log"
cp "$TEST_ROOT/original-env" "$ENV_FILE"
echo 'PASS: malformed configuration rejected without shell evaluation'

cp "$UNIT" "$TEST_ROOT/original-unit"
mv "$ENV_FILE" "$TEST_ROOT/saved-env"
ln -s "$TEST_ROOT/saved-env" "$ENV_FILE"
expect_failure preflight
rm "$ENV_FILE"; mv "$TEST_ROOT/saved-env" "$ENV_FILE"
echo 'PASS: symlink destination rejected'

FAIL_START=1
expect_failure run_install
cmp "$UNIT" "$TEST_ROOT/original-unit"
cmp "$ENV_FILE" "$TEST_ROOT/original-env"
[[ $(sha256sum "$BIN" | awk '{print $1}') == "$EXPECTED_SHA" ]]
FAIL_START=0
touch "$STATE_ACTIVE"
echo 'PASS: failed service start restores program, unit and original key'

FW_STATE=1
FW_MULTI=1
expect_failure preflight
FW_MULTI=0
FAIL_PERMANENT=1
expect_failure run_install
[[ ! -f "$TEST_ROOT/fw/runtime.public.34880_udp" ]]
cmp "$ENV_FILE" "$TEST_ROOT/original-env"
FAIL_PERMANENT=0
echo 'PASS: ambiguous firewall zones rejected; partial rule changes rolled back'

touch "$TEST_ROOT/fw/runtime.public.34880_udp" "$TEST_ROOT/fw/permanent.public.34880_udp"
(run_install) > "$TEST_ROOT/firewall.log" 2>&1
[[ -f "$TEST_ROOT/fw/runtime.public.34881_udp" && -f "$TEST_ROOT/fw/permanent.public.34881_udp" ]]
! grep -q 'firewall .*--reload' "$TRACE"
echo 'PASS: only required UDP ports added to runtime and permanent rules, without firewall reload'

# The installed account must never silently become root or an interactive account.
(
  BB_OFFLINE_SOURCE_ONLY=1 . "$SCRIPT_DIR/install.sh"
  getent() {
    case "$1" in
      group) echo 'beyondbridge-relay:x:995:' ;;
      passwd) echo 'beyondbridge-relay:x:0:995::/:/bin/bash' ;;
    esac
  }
  expect_failure ensure_account
)
echo 'PASS: unsafe existing service identity rejected'

# Exercise the uninstall script against fixture paths, never the runner's real system.
sed -e "s@/usr/local/bin/beyondbridge-relay@$BIN@g" \
    -e "s@/etc/systemd/system/beyondbridge-relay.service@$UNIT@g" \
    -e "s@/etc/beyondbridge-relay@$CONFIG_DIR@g" \
    -e "s@/run/beyondbridge-relay-install.lock@$RUNTIME/beyondbridge-relay-install.lock@g" \
    "$SCRIPT_DIR/uninstall.sh" > "$TEST_ROOT/uninstall-fixture.sh"
export -f systemctl
export TRACE STATE_ACTIVE STATE_ENABLED FAIL_START
bash "$TEST_ROOT/uninstall-fixture.sh" > "$TEST_ROOT/uninstall.log"
[[ ! -e "$BIN" && ! -e "$UNIT" && ! -e "$STATE_ACTIVE" && -f "$ENV_FILE" ]]
[[ $(sed -n 's/^BEYONDBRIDGE_RELAY_TOKEN=//p' "$ENV_FILE") == "$token" ]]
(run_install) > "$TEST_ROOT/after-uninstall.log" 2>&1
[[ $(sed -n 's/^BEYONDBRIDGE_RELAY_TOKEN=//p' "$ENV_FILE") == "$token" ]]
bash "$TEST_ROOT/uninstall-fixture.sh" --purge > "$TEST_ROOT/purge.log"
[[ ! -e "$BIN" && ! -e "$UNIT" && ! -e "$ENV_FILE" ]]
echo 'PASS: uninstall preserves key, reinstall reuses it, explicit purge removes it'
# Isolated legacy configuration migration, with an existing key that must not change.
(
  mkdir -m 700 -p "$LEGACY_CONFIG_DIR"
  printf 'BB_RELAY_TOKEN=%s\n' "$token" > "$LEGACY_CONFIG_DIR/relay.env"
  chmod 600 "$LEGACY_CONFIG_DIR/relay.env"
  migrate_legacy_node
  [[ $(sed -n 's/^BEYONDBRIDGE_RELAY_TOKEN=//p' "$ENV_FILE") == "$token" ]]
  [[ -f "$LEGACY_CONFIG_DIR/relay.env" && "$LEGACY_MIGRATED" == 1 ]]
)
echo 'PASS: legacy node key copied without changing original'
echo 'All offline installer fixture tests passed.'

