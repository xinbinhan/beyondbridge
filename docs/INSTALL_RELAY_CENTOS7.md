# CentOS 7 离线一键安装 P2P / 中继

适用于 CentOS Linux 7.x、x86_64、systemd。实际已提供的机器信息为 7.6.1810；安装逻辑另经 CentOS 7.9 / Bash 4.2 隔离测试。服务端固定为 v0.2.12，与手机、Mac 版本号独立。

## 内部命名迁移说明

下文下载链接对应已发布的旧版离线包，命令仍使用其实际 `bb-relay` 名称。新源码安装器已统一为 `beyondbridge-relay`，会保留旧节点密钥并迁移旧服务；新包使用新名称，不能与下面的历史文件名混用。完整说明见 [内部标识迁移](BRAND_MIGRATION.md)。

## 下载和安装

在 [v0.2.12 的 Assets](https://github.com/xinbinhan/beyondbridge/releases/tag/v0.2.12) 下载这两个文件，上传到服务器同一目录（例如 `/root/`）：

- `bb-relay-centos7-offline-v0.2.12-install.sh`：约 5.9 MB，包含服务程序的纯 ASCII 文本离线包，适合 lrzsz。
- `bb-relay-centos7-offline-v0.2.12-install.sh.sha256`：配套校验文件。

root 终端执行：

```bash
cd /root
sha256sum -c bb-relay-centos7-offline-v0.2.12-install.sh.sha256 &&
bash bb-relay-centos7-offline-v0.2.12-install.sh
```

服务器不需要访问 GitHub。安装启用 P2P 打洞和中继，使用无登录专用账户及开机自启；已有标准配置会保留节点密钥，重装会短暂重启服务。不安装桌面被控功能。

端口映射、安全组和出口防火墙放行 **UDP 34880、34881** 到虚拟机。脚本不会启用原本关闭的 firewalld，也不会替你配置机房出口。

客户端节点名称自定，地址填 `出口公网IP:34880`；密钥在服务器本机查看 `/etc/bb-relay/relay.env` 中的 `BB_RELAY_TOKEN`，不要公开或贴到问题反馈。控制端和被控端选择同一节点。

## 检查与卸载

```bash
systemctl is-active bb-relay
ss -lunp | grep -E ':34880|:34881'
journalctl -u bb-relay -n 30 --no-pager

# 只验证包，不安装
bash bb-relay-centos7-offline-v0.2.12-install.sh --verify
# 卸载并保留密钥
bash bb-relay-centos7-offline-v0.2.12-install.sh --uninstall
```

[完整说明与限制](../tools/deploy/offline-centos7/README_CN.txt) · [脚本源码和离线包构建工具](../tools/deploy/offline-centos7/)

源码目录中的 `install.sh` 只是安装逻辑，不含服务程序；应下载上面标明的完整离线包。校验可以发现损坏，不代表对所有代码或网络攻击的绝对安全保证。
