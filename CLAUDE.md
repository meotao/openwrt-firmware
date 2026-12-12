project: openwrt-firmware - 基于 ImmortalWrt 25.12.1 (Linux 6.12.94 / APK) 的多机型 OpenWrt 固件构建工程，集成 MaoFan 主题、OpenSurge + OpenClash 共存与 Linux 6.12 锁版 TurboACC
stack: ImmortalWrt 25.12.1 (974af2e) + Linux 6.12.94 + APK + GitHub Actions + Bash + Python 3 + OpenWrt Kconfig + MaoFan v1.2.0 + OpenSurge v0.2.2 + bmgsw v1.1.0
directory:
  .github/: GitHub Actions 工作流编排（1 个子目录：workflows/）
  configs/: 正交三层 OpenWrt Kconfig 配置（3 个子目录：common/、platforms/、devices/）
  files/: 固件 rootfs 覆盖文件、uci-defaults 钩子、sysctl 调优、hotplug 触发器与双模（APK/OPKG）软件源自动选源组件（2 个子目录：etc/、usr/）
  scripts/: 源码集成、MaoFan 补丁、OpenSurge 预置资产集成、Feeds 修补、配置合成、产物收集与仓库校验门禁脚本
config:
  scripts/versions.env: 全仓唯一锁版与平台 Vermagic 常量清单
  .github/workflows/build-firmware.yml: 仓库门禁校验与三机型参数化编译发布工作流
  scripts/verify-repo.sh: 本地与 CI 共用的语法、包集合、锁版与文档同构门禁入口
