module: configs/devices/
level: L2
parent: ../CLAUDE.md
members:
  seed-ac2.config: BeeconMini SEED AC2 差异配置，启用官方用户态 bmgsw、mdio-netlink 与 i2c-gpio，关闭 MT7981 Wi-Fi 固件与 wpad/hostapd/iw 用户态组件
  rax3000m-emmc.config: CMCC RAX3000M eMMC 差异配置，启用适配 hanwckf/Kwrt 7 分区不死 U-Boot 的 cmcc_rax3000m-emmc (.bin)、MT7981B Wi-Fi 6 与 256MB rootfs
  x86-64.config: x86-64 通用设备差异配置，启用 generic profile 与 qemu-ga
protocol: [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
