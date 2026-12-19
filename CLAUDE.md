project: openwrt-firmware (25.12-rax3000m-emmc) - CMCC RAX3000M eMMC 专用官方 ImmortalWrt 25.12.2 固件构建分支（hanwckf 7 分区 .bin + TurboACC 6.12 + 引用 openwrt-common）
stack: Official ImmortalWrt v25.12.2 (4fc16f2) + Linux 6.12.103 + APK + GitHub Actions + Bash + Python 3 + OpenWrt Kconfig + TurboACC 6.12 + openwrt-common (MaoFan v1.3.1 / OpenSurge v0.3.1)
directory:
  .github/: GitHub Actions 单机型编译与自动发布工作流（1 个子目录：workflows/）
  configs/: RAX3000M eMMC 精简 Kconfig 配置（platform.config / device.config / sfe.config），构建期叠加 openwrt-common/configs/common-apps.config
  files/: RAX3000M eMMC 专属加速默认态钩子（etc/uci-defaults/94-accel-defaults）
  scripts/: 公共仓定位、TurboACC 6.12 集成、RAX3000M eMMC 机型注入、Feeds/默认态/配置合成、产物收集与门禁脚本
config:
  scripts/versions.env: 设备分支锁版锚点（COMMON_REF / 官方 ImmortalWrt 25.12.2 / TurboACC 6.12 / Filogic Vermagic）
  .github/workflows/build-firmware.yml: RAX3000M eMMC 门禁校验与自动发布工作流
  scripts/verify-repo.sh: 联动 openwrt-common 门禁与本分支静态/锁版/配置/GEB 校验入口
