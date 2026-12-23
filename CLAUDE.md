project: openwrt-firmware (25.12-x86-64) - x86-64 专用官方 ImmortalWrt 25.12.2 固件构建分支（零内核补丁 + FlowCone 0.2.7 + 原生 fw4 软卸载 + BBR + 官方内核 ABI 对齐 + 引用 openwrt-common）
stack: ImmortalWrt v25.12.2 (4fc16f29) + Linux 6.12.103 + APK + GitHub Actions + Bash + OpenWrt Kconfig + FlowCone 0.2.7 (Rust/aya eBPF TCX) + openwrt-common (MaoFan v1.3.2 / OpenFlow / OpenClash 备选)
directory:
  .github/: GitHub Actions 单机型编译与自动发布工作流（1 个子目录：workflows/）
  configs/: x86-64 精简 Kconfig 配置（platform.config / device.config），构建期叠加 openwrt-common/configs/common-apps.config；kernel/ 存放官方 25.12.2 x86-64 内核 ABI 静态基线
  files/: x86-64 专属加速与 BBR 默认态钩子（etc/uci-defaults/94-accel-defaults 与 etc/sysctl.d/99-x86-bbr.conf）
  scripts/: 公共仓定位、FlowCone 0.2.7 集成、Feeds/默认态/配置合成、内核 ABI 门禁、产物收集、QEMU 冒烟与门禁脚本
config:
  scripts/versions.env: 设备分支锁版锚点（COMMON_REF / ImmortalWrt 25.12.2 / FlowCone 0.2.7 / 官方 kernel-debug SHA-256 / x86-64 Vermagic）
  .github/workflows/build-firmware.yml: x86-64 门禁校验、编译后内核 ABI 门禁、QEMU 冒烟与自动发布工作流
  scripts/verify-kernel-abi.sh: x86-64 内核 ABI 门禁入口（官方 kmods 可安全复用的唯一依据）
  scripts/verify-repo.sh: 联动 openwrt-common 门禁与本分支静态/锁版/FlowCone/零 TurboACC/ABI 自测/GEB 校验入口
