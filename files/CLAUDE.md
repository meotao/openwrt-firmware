module: files/
level: L2
parent: ../CLAUDE.md
members:
  etc/: x86-64 专属 rootfs 覆盖层，含 etc/uci-defaults/94-accel-defaults（原生 fw4 软卸载 + FlowCone 默认态）与 etc/sysctl.d/99-x86-bbr.conf（原生 BBR 拥塞控制）
protocol: [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
