module: configs/
level: L2
parent: ../CLAUDE.md
members:
  platform.config: x86-64 平台基础 Kconfig（GRUB BIOS+UEFI、256MB rootfs、virtio/USB3/pciutils/lm-sensors）
  device.config: x86-64 设备差异配置（qemu-ga、FlowCone 0.2.7 + nat6 + LuCI 中文包 + kmod-sched-bpf，显式禁用 TurboACC）
protocol: [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
