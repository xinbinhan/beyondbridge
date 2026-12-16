#!/bin/bash
# Keep credentials and firewall policy unless explicitly requested otherwise.
set -euo pipefail
PATH=/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/bin
umask 077
PURGE=0
case "${1:-}" in
  '') ;;
  --purge) [[ $# == 1 ]] || exit 2; PURGE=1 ;;
  -h|--help) printf '用法：sudo bash uninstall.sh [--purge]\n默认保留节点密钥；--purge 删除密钥。\n'; exit 0 ;;
  *) printf '未知参数\n' >&2; exit 2 ;;
esac
[[ $(id -u) == 0 ]] || { printf '请使用 root 运行\n' >&2; exit 1; }
for path in /usr/local/bin/beyondbridge-relay /etc/systemd/system/beyondbridge-relay.service /etc/beyondbridge-relay /etc/beyondbridge-relay/relay.env /run/beyondbridge-relay-install.lock; do
  [[ ! -L "$path" ]] || { printf '拒绝操作符号链接：%s\n' "$path" >&2; exit 1; }
  if [[ -e "$path" ]]; then
    [[ $(stat -c %u "$path") == 0 ]] || { printf '路径并非 root 拥有：%s\n' "$path" >&2; exit 1; }
  fi
done
exec 9>/run/beyondbridge-relay-install.lock
flock -n 9 || { printf '另一个安装或卸载任务正在执行\n' >&2; exit 1; }
if [[ -f /etc/systemd/system/beyondbridge-relay.service ]] || systemctl is-active --quiet beyondbridge-relay.service; then
  systemctl stop beyondbridge-relay.service
fi
systemctl disable beyondbridge-relay.service >/dev/null 2>&1 || true
rm -f -- /etc/systemd/system/beyondbridge-relay.service /usr/local/bin/beyondbridge-relay
systemctl daemon-reload
if [[ "$PURGE" == 1 ]]; then
  rm -f -- /etc/beyondbridge-relay/relay.env
  rmdir /etc/beyondbridge-relay 2>/dev/null || true
  printf '已卸载程序并删除节点密钥。\n'
else
  printf '已卸载程序，节点密钥保留在 /etc/beyondbridge-relay/relay.env。\n'
fi
printf '未删除服务账户或修改防火墙规则；若不再使用节点，请在机房出口关闭对应端口映射。\n'
