module: configs/
level: L2
parent: ../CLAUDE.md
members:
  platform.config: x86-64 平台基础 Kconfig（GRUB BIOS+UEFI、256MB rootfs、virtio/USB3/pciutils/lm-sensors）
  device.config: x86-64 设备差异配置（qemu-ga、FlowCone 0.2.7 + nat6 + LuCI 中文包 + kmod-sched-bpf，官方内核 BTF 等 12 项对齐，显式禁用 TurboACC）
  kernel/: 官方 25.12.2 x86-64 内核 ABI 静态基线目录，含 sha256sums 与三份 official-25.12.2-x86-64 基线（.config.set / .config / .symvers.zst；类型布局在 CI 使用同版 pahole 双边对比锁定 SHA-256 的官方 kernel-debug.tar.zst）
protocol: [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
