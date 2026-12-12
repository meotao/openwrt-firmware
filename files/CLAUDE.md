module: files/
level: L2
parent: ../CLAUDE.md
members:
  etc/: 固件配置覆盖目录，含 uci-defaults/（MaoFan 默认主题与采集器兜底、uhttpd 上传修复、Aethersailor IPv6、软件源初始化、双代理共存/TurboACC 方案 2/rpcd 90s/关 dnsmasq DNS 劫持、Aethersailor OpenClash 预配置、KMS/UPnP 默认自启及 nlbwmon 2MB/log_size 256KB 缓冲调优）、sysctl.d/99-router-tuning.conf（UDP rmem_max=2MB 调优）、pkg-mirrors.list（7 镜像候选池）、hotplug.d/iface/96-pkg-mirror（WAN 联网触发选源）与 hotplug.d/ntp/（96-pkg-mirror NTP 选源 + 97-opensurge-geodata-mtime 预置 Geodata 时间戳校准）
  usr/: 固件运行期工具目录，含 sbin/pkg-select-mirror（自动识别 APK/OPKG 并行测速并原子切换最快镜像源，同步清理失效源）
protocol: [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
