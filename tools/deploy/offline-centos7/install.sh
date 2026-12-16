#!/bin/bash
# Fixed-version, offline CentOS 7.x installer. No network downloads or online updater.
set -euo pipefail
PATH=/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/bin
umask 077

BASE_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
SOURCE_BIN="$BASE_DIR/beyondbridge-relay"
EXPECTED_SHA=34796435e729a3f77457684ccd5d4a8b3f3367b51edf4845025e592dee78a339
VERSION=v0.2.12
BIN=/usr/local/bin/beyondbridge-relay
CONFIG_DIR=/etc/beyondbridge-relay
ENV_FILE="$CONFIG_DIR/relay.env"
UNIT=/etc/systemd/system/beyondbridge-relay.service
SERVICE=beyondbridge-relay.service
ACCOUNT=beyondbridge-relay
OS_FILE=/etc/os-release
SYSTEMD_MARKER=/run/systemd/system
RUNTIME=/run
ZONE=""
CHECK_ONLY=0
WORK=""
STAGE=""
ROLLBACK=0
LEGACY_CONFIG_DIR=/etc/bb-relay
LEGACY_UNIT=/etc/systemd/system/bb-relay.service
LEGACY_BIN=/usr/local/bin/bb-relay
LEGACY_MIGRATED=0
LEGACY_ACTIVE=0
LEGACY_ENABLED=0
WAS_ACTIVE=0
WAS_ENABLED=0
FW_RUNTIME=""
FW_PERMANENT=""

die() { printf '错误：%s\n' "$*" >&2; exit 1; }
say() { printf '%s\n' "$*"; }

safe_dir() {
  local path=$1 mode
  [[ -d "$path" && ! -L "$path" ]] || die "目录不存在或是符号链接：$path"
  [[ $(stat -c %u "$path") == 0 ]] || die "目录必须由 root 拥有：$path"
  mode=$(stat -c %a "$path")
  (( (8#$mode & 022) == 0 )) || die "目录不能允许组或其他用户写入：$path"
}

safe_file() {
  local path=$1 mode
  [[ ! -L "$path" ]] || die "拒绝覆盖符号链接：$path"
  if [[ -e "$path" ]]; then
    [[ -f "$path" && $(stat -c %u "$path") == 0 ]] || die "目标不是 root 拥有的普通文件：$path"
    mode=$(stat -c %a "$path")
    (( (8#$mode & 022) == 0 )) || die "目标文件允许非 root 写入：$path"
  fi
}

verify_binary() {
  local path=$1 actual
  [[ -f "$path" && ! -L "$path" ]] || die "找不到普通程序文件：$path"
  actual=$(sha256sum "$path")
  [[ ${actual%% *} == "$EXPECTED_SHA" ]] || die "程序 SHA-256 不匹配，停止安装"
}

select_firewall_zone() {
  local active count
  if ! command -v firewall-cmd >/dev/null || ! firewall-cmd --state >/dev/null 2>&1; then
    [[ -z "$ZONE" ]] || die "firewalld 未运行，不能使用 --firewall-zone"
    say 'firewalld 未运行：保持现状，不启动防火墙，也不修改 iptables。'
    return
  fi
  if [[ -z "$ZONE" ]]; then
    active=$(firewall-cmd --get-active-zones | awk '/^[^[:space:]]/ {print $1}')
    count=$(printf '%s\n' "$active" | awk 'NF {n++} END {print n+0}')
    case "$count" in
      0) ZONE=$(firewall-cmd --get-default-zone) ;;
      1) ZONE=$active ;;
      *) die "有多个活动防火墙区域，请通过 --firewall-zone 区域名明确选择" ;;
    esac
  fi
  [[ "$ZONE" =~ ^[a-zA-Z0-9_-]+$ ]] || die "防火墙区域名无效"
  firewall-cmd --get-zones | tr ' ' '\n' | grep -Fxq -- "$ZONE" || die "防火墙区域不存在：$ZONE"
}

preflight() {
  [[ $(id -u) == 0 ]] || die "请用 root 运行：sudo bash install.sh"
  local cmd ID="" VERSION_ID=""
  for cmd in uname stat sha256sum install getent groupadd useradd systemctl od tr awk grep sed mktemp flock cp mv chmod chown sleep rm dirname cat; do
    command -v "$cmd" >/dev/null || die "缺少系统命令：$cmd；本安装包不会联网安装依赖"
  done
  [[ -r "$OS_FILE" ]] || die '无法读取系统信息'
  # Only the operating system's own root-managed file is sourced, never relay.env.
  . "$OS_FILE"
  [[ "$ID" == centos && ${VERSION_ID%%.*} == 7 ]] || die "仅支持 CentOS 7.x，检测到：$ID $VERSION_ID"
  [[ $(uname -m) == x86_64 ]] || die '此离线包仅支持 x86_64'
  [[ -d "$SYSTEMD_MARKER" ]] || die '需要正在运行的 systemd；不支持没有 systemd 的普通容器'
  say "检测到：${PRETTY_NAME:-CentOS $VERSION_ID}，x86_64"
  verify_binary "$SOURCE_BIN"
  safe_dir "$(dirname -- "$BIN")"
  safe_dir "$(dirname -- "$UNIT")"
  [[ ! -e "$CONFIG_DIR" && ! -L "$CONFIG_DIR" ]] || safe_dir "$CONFIG_DIR"
  safe_file "$BIN"; safe_file "$UNIT"; safe_file "$ENV_FILE"
  select_firewall_zone
}

ensure_account() {
  local passwd_entry uid gid shell account_gid
  getent group "$ACCOUNT" >/dev/null || groupadd --system "$ACCOUNT"
  account_gid=$(getent group "$ACCOUNT" | awk -F: '{print $3}')
  [[ "$account_gid" =~ ^[0-9]+$ && "$account_gid" != 0 ]] || die '服务组不安全'
  if ! getent passwd "$ACCOUNT" >/dev/null; then
    useradd --system --gid "$ACCOUNT" --no-create-home --shell /sbin/nologin "$ACCOUNT"
  fi
  passwd_entry=$(getent passwd "$ACCOUNT")
  uid=$(printf '%s\n' "$passwd_entry" | awk -F: '{print $3}')
  gid=$(printf '%s\n' "$passwd_entry" | awk -F: '{print $4}')
  shell=$(printf '%s\n' "$passwd_entry" | awk -F: '{print $7}')
  [[ "$uid" =~ ^[0-9]+$ && "$uid" != 0 && "$gid" == "$account_gid" ]] || die '已有服务账户身份不安全'
  case "$shell" in /sbin/nologin|/usr/sbin/nologin|/bin/false) ;; *) die '已有 beyondbridge-relay 账户允许交互登录，停止安装' ;; esac
}

read_or_generate_token() {
  local token
  if [[ -e "$ENV_FILE" ]]; then
    # Accept exactly the documented single assignment; do not evaluate shell code.
    [[ $(grep -c '^BEYONDBRIDGE_RELAY_TOKEN=' "$ENV_FILE") == 1 ]] || die '已有配置中的密钥字段缺失或重复'
    token=$(sed -n 's/^BEYONDBRIDGE_RELAY_TOKEN=//p' "$ENV_FILE")
    [[ "$token" =~ ^[0-9a-fA-F]{64}$ ]] || die '已有密钥格式异常，停止安装以免覆盖原密钥'
    say '保留已有节点密钥。' >&2
  else
    token=$(od -An -N32 -tx1 /dev/urandom | tr -d '[:space:]')
    [[ "$token" =~ ^[0-9a-f]{64}$ ]] || die '无法生成强随机密钥，停止安装'
  fi
  printf '%s' "$token"
}

write_unit() {
  cat > "$UNIT" <<'UNIT_EOF'
[Unit]
Description=Beyond Bridge P2P and Relay
After=network.target

[Service]
Type=simple
User=beyondbridge-relay
Group=beyondbridge-relay
EnvironmentFile=/etc/beyondbridge-relay/relay.env
ExecStart=/usr/local/bin/beyondbridge-relay server -listen 0.0.0.0:34880 -probe-listen 0.0.0.0:34881 -token ${BEYONDBRIDGE_RELAY_TOKEN} -max-relay-mbps 50 -max-rooms 32
Restart=on-failure
RestartSec=3
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=full
ProtectHome=true
UMask=0077
LimitNOFILE=8192

[Install]
WantedBy=multi-user.target
UNIT_EOF
  chmod 0644 "$UNIT"
  chown root:root "$UNIT"
}

open_firewall() {
  local port
  [[ -n "$ZONE" ]] || return 0
  for port in 34880/udp 34881/udp; do
    if ! firewall-cmd --zone="$ZONE" --query-port="$port" >/dev/null; then
      firewall-cmd --zone="$ZONE" --add-port="$port" >/dev/null
      FW_RUNTIME="$FW_RUNTIME $port"
    fi
    if ! firewall-cmd --permanent --zone="$ZONE" --query-port="$port" >/dev/null; then
      firewall-cmd --permanent --zone="$ZONE" --add-port="$port" >/dev/null
      FW_PERMANENT="$FW_PERMANENT $port"
    fi
  done
  say "已在 $ZONE 区域放行 UDP 34880、34881；没有重载整个防火墙。"
}

cleanup() {
  local code=$? path name port restore
  trap - EXIT
  set +e
  if [[ "$ROLLBACK" == 1 ]]; then
    say '安装未完成，正在恢复原程序、配置与服务状态。' >&2
    systemctl stop "$SERVICE" >/dev/null 2>&1
    for name in binary unit env; do
      case "$name" in binary) path=$BIN ;; unit) path=$UNIT ;; env) path=$ENV_FILE ;; esac
      if [[ -f "$WORK/$name" ]]; then
        restore=$(mktemp "$(dirname -- "$path")/.beyondbridge-relay-restore.XXXXXX")
        if cp -p -- "$WORK/$name" "$restore"; then mv -f -- "$restore" "$path"; else rm -f -- "$restore"; fi
      else
        rm -f -- "$path"
      fi
    done
    command -v restorecon >/dev/null && restorecon "$BIN" "$ENV_FILE" "$UNIT" >/dev/null 2>&1
    systemctl daemon-reload
    if [[ "$WAS_ENABLED" == 1 ]]; then systemctl enable "$SERVICE" >/dev/null 2>&1; else systemctl disable "$SERVICE" >/dev/null 2>&1; fi
    if [[ "$WAS_ACTIVE" == 1 ]] && ! systemctl start "$SERVICE"; then
      say '原服务未能重新启动，请检查 journalctl -u beyondbridge-relay。' >&2
    fi
    for port in $FW_RUNTIME; do firewall-cmd --zone="$ZONE" --remove-port="$port" >/dev/null 2>&1; done
    for port in $FW_PERMANENT; do firewall-cmd --permanent --zone="$ZONE" --remove-port="$port" >/dev/null 2>&1; done
  fi
  if [[ "$code" != 0 && "$LEGACY_MIGRATED" == 1 ]]; then
    [[ -e "$LEGACY_UNIT" || ! -f "$CONFIG_DIR/migration-backup/bb-relay.service" ]] || cp -p "$CONFIG_DIR/migration-backup/bb-relay.service" "$LEGACY_UNIT"
    [[ -e "$LEGACY_BIN" || ! -f "$CONFIG_DIR/migration-backup/bb-relay" ]] || cp -p "$CONFIG_DIR/migration-backup/bb-relay" "$LEGACY_BIN"
    systemctl daemon-reload
    [[ "$LEGACY_ENABLED" != 1 ]] || systemctl enable bb-relay.service >/dev/null 2>&1
    [[ "$LEGACY_ACTIVE" != 1 ]] || systemctl start bb-relay.service
  fi
  [[ -z "$STAGE" ]] || rm -f -- "$STAGE"
  if [[ -n "$WORK" && "$WORK" == "$RUNTIME"/beyondbridge-relay-install.* ]]; then rm -rf -- "$WORK"; fi
  exit "$code"
}

migrate_legacy_node() {
  local old_env="$LEGACY_CONFIG_DIR/relay.env"
  [[ -f "$old_env" ]] || return 0
  safe_dir "$LEGACY_CONFIG_DIR"
  safe_file "$old_env"
  safe_file "$LEGACY_UNIT"
  safe_file "$LEGACY_BIN"
  install -d -o root -g root -m 0700 "$CONFIG_DIR"
  if [[ ! -f "$ENV_FILE" ]]; then
    sed 's/^BB_RELAY_/BEYONDBRIDGE_RELAY_/' "$old_env" > "$ENV_FILE"
    chmod 0600 "$ENV_FILE"
  fi
  systemctl is-active --quiet bb-relay.service && LEGACY_ACTIVE=1 || true
  systemctl is-enabled --quiet bb-relay.service && LEGACY_ENABLED=1 || true
  LEGACY_MIGRATED=1
  systemctl stop bb-relay.service
  systemctl disable bb-relay.service >/dev/null 2>&1 || true
}

install_node() {
  local token
  safe_dir "$RUNTIME"
  safe_file "$RUNTIME/beyondbridge-relay-install.lock"
  exec 9>"$RUNTIME/beyondbridge-relay-install.lock"
  flock -n 9 || die '另一个安装任务正在执行'
  WORK=$(mktemp -d "$RUNTIME/beyondbridge-relay-install.XXXXXX")
  trap cleanup EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  # Hash the protected staged copy before ever executing it (avoid source-file races).
  STAGE=$(mktemp "$(dirname -- "$BIN")/.beyondbridge-relay-stage.XXXXXX")
  install -o root -g root -m 0700 -- "$SOURCE_BIN" "$STAGE"
  verify_binary "$STAGE"
  if command -v restorecon >/dev/null; then restorecon "$STAGE"; fi
  [[ $("$STAGE" version) == "Beyond Bridge Service $VERSION" ]] || die '程序版本检查失败'
  migrate_legacy_node
  ensure_account
  token=$(read_or_generate_token)
  [[ ! -f "$BIN" ]] || cp -p -- "$BIN" "$WORK/binary"
  [[ ! -f "$UNIT" ]] || cp -p -- "$UNIT" "$WORK/unit"
  [[ ! -f "$ENV_FILE" ]] || cp -p -- "$ENV_FILE" "$WORK/env"
  systemctl is-active --quiet "$SERVICE" && WAS_ACTIVE=1 || true
  systemctl is-enabled --quiet "$SERVICE" && WAS_ENABLED=1 || true
  ROLLBACK=1
  systemctl stop "$SERVICE" >/dev/null 2>&1 || [[ "$WAS_ACTIVE" == 0 ]]
  chmod 0755 "$STAGE"
  mv -f -- "$STAGE" "$BIN"
  STAGE=""
  install -d -o root -g root -m 0700 "$CONFIG_DIR"
  printf 'BEYONDBRIDGE_RELAY_TOKEN=%s\n' "$token" > "$ENV_FILE"
  chmod 0600 "$ENV_FILE"
  chown root:root "$ENV_FILE"
  unset token
  write_unit
  if command -v restorecon >/dev/null; then restorecon "$BIN" "$ENV_FILE" "$UNIT"; fi
  systemctl daemon-reload
  systemctl enable "$SERVICE"
  systemctl start "$SERVICE"
  sleep 1
  systemctl is-active --quiet "$SERVICE" || die '服务未正常运行；请查看 journalctl -u beyondbridge-relay（密钥请勿公开）'
  open_firewall
  if [[ "$LEGACY_MIGRATED" == 1 ]]; then
    install -d -o root -g root -m 0700 "$CONFIG_DIR/migration-backup"
    if [[ -f "$LEGACY_UNIT" ]]; then mv "$LEGACY_UNIT" "$CONFIG_DIR/migration-backup/bb-relay.service"; fi
    if [[ -f "$LEGACY_BIN" ]]; then mv "$LEGACY_BIN" "$CONFIG_DIR/migration-backup/bb-relay"; fi
    systemctl daemon-reload
  fi
  ROLLBACK=0
  say '安装完成：P2P 打洞 + 中继，低权限 beyondbridge-relay 用户，开机自启。'
  say '端口：UDP 34880、34881；单房间中继限速 50Mbps；最多 32 个房间。'
  say '请在机房出口映射这两个 UDP 端口到本机，保持内外端口一致。'
  say '查看运行状态：systemctl is-active beyondbridge-relay'
  say "仅在本机查看密钥：sed -n 's/^BEYONDBRIDGE_RELAY_TOKEN=//p' /etc/beyondbridge-relay/relay.env"
  say '该程序版本的密钥仍会进入进程参数，请勿给不可信用户本机登录权限。'
}

main() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --check) CHECK_ONLY=1; shift ;;
      --firewall-zone) [[ $# -ge 2 ]] || die '--firewall-zone 需要参数'; ZONE=$2; shift 2 ;;
      -h|--help) say '用法：sudo bash install.sh [--check] [--firewall-zone public]'; return ;;
      *) die "未知参数：$1" ;;
    esac
  done
  preflight
  if [[ "$CHECK_ONLY" == 1 ]]; then say '只读预检查通过；尚未安装或启动服务。'; return; fi
  install_node
}

if [[ ${BB_OFFLINE_SOURCE_ONLY:-0} != 1 ]]; then main "$@"; fi
