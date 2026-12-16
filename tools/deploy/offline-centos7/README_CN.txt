BB远控 / Beyond Bridge — CentOS 7.x 离线一键安装包

适用范围
- CentOS Linux 7.x x86_64 虚拟机，使用 systemd。
- 以实际系统信息为准：先前机器是 CentOS 7.6.1810，不是 7.9。
- 固定服务端版本 v0.2.12，与手机/电脑客户端的版本号独立。
- P2P 打洞和中继同时启用；不安装被控桌面或远程 Shell。
- 无需访问 GitHub；不会下载任何程序、脚本、依赖或执行在线升级。

上传与解包
1. 推荐使用 SFTP/SCP 上传 .tar.gz 文件到 /root/。
2. 如果你的 lrzsz 传二进制出错，上传同名 .tar.gz.b64 纯文本文件，然后执行：
   cd /root
   base64 -d beyondbridge-relay-centos7-offline-v0.2.12.tar.gz.b64 > beyondbridge-relay-centos7-offline-v0.2.12.tar.gz
3. 执行：
   tar -xzf beyondbridge-relay-centos7-offline-v0.2.12.tar.gz
   cd beyondbridge-relay-centos7-offline-v0.2.12
   sha256sum -c SHA256SUMS.txt
   校验全部显示 OK 后，再执行安装。

一键安装（root 终端）
   bash install.sh

更简单的单文件方式（推荐，适合你的 lrzsz 上传环境）
- beyondbridge-relay-centos7-offline-v0.2.12-install.sh 是包含完整程序的纯 ASCII 文本离线包。
- 上传这个 .sh 文件，不需要另外上传程序或下载任何东西。
- 可先上传同名 .sha256 文件并执行：
  sha256sum -c beyondbridge-relay-centos7-offline-v0.2.12-install.sh.sha256
- 校验后执行：
  bash beyondbridge-relay-centos7-offline-v0.2.12-install.sh
- 仅验证包内所有文件、不修改服务：
  bash beyondbridge-relay-centos7-offline-v0.2.12-install.sh --verify
- 仅检查系统环境、不安装：
  bash beyondbridge-relay-centos7-offline-v0.2.12-install.sh --check
- 卸载但保留密钥：
  bash beyondbridge-relay-centos7-offline-v0.2.12-install.sh --uninstall
- 卸载并删除密钥：
  bash beyondbridge-relay-centos7-offline-v0.2.12-install.sh --uninstall --purge
- 单文件脚本会在 root 私有临时目录中解码并强制校验离线包，然后运行对应脚本，结束后清理临时目录。

可选：只检查环境和程序校验，不安装
   bash install.sh --check

安装行为
- 程序 SHA-256 固定在安装脚本内，校验不通过就停止。
- 实际执行前，再对 root 专用临时副本校验，避免源文件被替换。
- 创建 beyondbridge-relay 专用无登录账户；创建失败或已有账户身份不安全就停止，绝不回退 root。
- 使用 /usr/local/bin/beyondbridge-relay 与 beyondbridge-relay.service。
- 密钥使用系统随机源生成，不显示在安装输出中；保存为 root 拥有的 0600 配置。
- 如果已按前面的手动步骤安装，重复运行会保留原来的 64 位十六进制密钥。
- 配置格式异常会停止，不会直接覆盖已有密钥。
- 已有服务会短暂重启。安装失败会尝试回滚原程序、配置和服务启用状态。
- 保留原 SELinux 设置，不使用 chmod 777、不关闭防火墙、不安装在线更新器。
- 默认监听 UDP 34880、34881，单房间中继限速 50Mbps，最多 32 个房间。

防火墙
- firewalld 未运行：保持现状，不自动启动，不改动现有 iptables/nftables。
- firewalld 已运行且只有一个活动区域：只为该区域添加 UDP 34880、34881。
- 没有活动区域：使用 firewalld 默认区域；多个活动区域则停止安装并要求明确选择：
   bash install.sh --firewall-zone public
   将 public 替换为实际承载节点流量的区域。
- 同时添加运行时和永久规则，不执行整体 reload，避免丢失其他运行时规则。
- 发生安装错误时，只尝试撤销本次新加的端口规则。
- 云平台安全组、机房出口设备、其他主机防火墙规则仍需按实际网络单独配置。

机房出口端口映射
   公网 UDP 34880 -> 虚拟机固定内网 IP:34880
   公网 UDP 34881 -> 虚拟机固定内网 IP:34881
内外端口保持一致，不要设置整机 DMZ，也不需要映射 SSH 到公网。

检查与管理
   systemctl is-active beyondbridge-relay
   ss -lunp | grep -E ':34880|:34881'
   journalctl -u beyondbridge-relay -n 30 --no-pager
   systemctl restart beyondbridge-relay
   systemctl stop beyondbridge-relay

仅在自己的终端查看密钥（不要把输出或二维码公开）
   sed -n 's/^BEYONDBRIDGE_RELAY_TOKEN=//p' /etc/beyondbridge-relay/relay.env

客户端添加私人节点
   名称：自定义，例如“我的机房节点”
   地址：机房出口公网 IP:34880
   密钥：上面的密钥
电脑端勾选挂载此节点，手机连接时也选此节点。分别用移动数据验证 P2P 和强制中继。

卸载
   bash uninstall.sh
默认停止/禁用服务并删除程序和 unit，保留节点密钥，方便以后重装。
彻底删除节点密钥：
   bash uninstall.sh --purge
不会删除服务账户或擅自移除防火墙规则；不再使用节点时，请按机房策略关闭端口映射。

安全与验证范围
- 原始程序来自 xinbinhan/beyondbridge 的 v0.2.12 固定发布：
  https://github.com/xinbinhan/beyondbridge/releases/tag/v0.2.12
- 原始程序 SHA-256：
  34796435e729a3f77457684ccd5d4a8b3f3367b51edf4845025e592dee78a339
- 这是离线部署封装，不是完整的程序安全加固或“无病毒”证明。
- v0.2.12 的节点密钥仍会进入服务进程参数；不要给不可信用户虚拟机登录权限。
- CentOS 7 已停止官方维护，离线安装包不能修复操作系统本身的漏洞。
- 已有程序在先前 CentOS 7.6.1810 机器上运行成功。安装脚本在独立 CI 与 CentOS 7 用户空间中进行隔离流程测试；这些测试不替代实际虚拟机的 systemd、SELinux、出口网络验收。
- 每台新节点独立生成密钥，不要把旧节点的 relay.env 一起复制过去。
