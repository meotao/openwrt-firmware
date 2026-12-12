module: configs/common/
level: L2
parent: ../CLAUDE.md
members:
  base.config: 全机型通用应用栈，声明 dnsmasq-full、luci-app-package-manager、MaoFan 4 包、OpenSurge 与 OpenClash 共存、宿主机 BPF 工具链、禁用 Ruby YJIT、TurboACC、nlbwmon、vlmcsd 与基础工具（移除 OAF）
  sfe.config: TurboACC Shortcut-FE CM 可选叠加片段，启用 kmod-shortcut-fe 与 kmod-shortcut-fe-cm（与 fast-classifier 互斥）
protocol: [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
