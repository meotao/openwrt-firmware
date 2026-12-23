project: openwrt-firmware (25.12-rax3000m-emmc) - CMCC RAX3000M eMMC 专用官方 ImmortalWrt 25.12.2 固件构建分支（hanwckf 7 分区 .bin + TurboACC 6.12 + 官方内核 ABI 对齐 + 引用 openwrt-common）
stack: Official ImmortalWrt v25.12.2 (4fc16f29) + Linux 6.12.103 + APK + GitHub Actions + Bash + Python 3 + OpenWrt Kconfig + TurboACC 6.12 + openwrt-common (MaoFan v1.3.2 / OpenFlow / OpenClash 备选)
directory:
  .github/: GitHub Actions 单机型编译与自动发布工作流（1 个子目录：workflows/）
  configs/: RAX3000M eMMC 精简 Kconfig 配置（platform.config / device.config），构建期叠加 openwrt-common/configs/common-apps.config；kernel/ 存放官方 25.12.2 filogic 内核 ABI 基线
  files/: RAX3000M eMMC 专属加速默认态钩子（etc/uci-defaults/94-accel-defaults）
  patches/: 官方上游软件包的附加补丁（fullconenat-nft 永不占用 ctnetlink 通知槽）
  scripts/: 公共仓定位、TurboACC 6.12 集成、RAX3000M eMMC 机型注入、Feeds/默认态/配置合成、内核 ABI 门禁、产物收集与门禁脚本
config:
  scripts/versions.env: 设备分支锁版锚点（COMMON_REF / 官方 ImmortalWrt 25.12.2 / TurboACC 6.12 / Filogic Vermagic）
  .github/workflows/build-firmware.yml: RAX3000M eMMC 门禁校验、编译后内核 ABI 门禁与自动发布工作流
  scripts/verify-kernel-abi.sh: 内核 ABI 门禁入口（官方 kmods 可安全复用的唯一依据）
  scripts/verify-repo.sh: 联动 openwrt-common 门禁与本分支静态/锁版/配置/ABI 自测/GEB 校验入口
