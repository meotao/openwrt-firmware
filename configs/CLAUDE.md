module: configs/
level: L2
parent: ../CLAUDE.md
members:
  platform.config: MediaTek Filogic 平台基础 Kconfig（DSA + USB3）
  device.config: RAX3000M eMMC 设备差异配置（MT7915E Wi-Fi 6、256MB rootfs、TurboACC 6.12、官方内核 BTF 等 14 项对齐）
  kernel/: 官方 25.12.2 mediatek/filogic 内核 ABI 基线目录，含 sha256sums 与四份 official-25.12.2-filogic 基线（.config.set / .config / .symvers.zst / pahole 1.31 .pahole.zst）
protocol: [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
