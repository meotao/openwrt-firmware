module: scripts/
level: L2
parent: ../CLAUDE.md
members:
  versions.env: RAX3000M eMMC 分支版本锚点（COMMON_REF / 官方 ImmortalWrt 25.12.2 / TurboACC 6.12 / Filogic Vermagic）
  common-lib.sh: 公共仓路径解析辅助函数（COMMON_LOCAL_DIR -> common/ -> ../openwrt-common）
  integrate-turboacc.sh: 集成锁定提交版 TurboACC 6.12、精简中文菜单名为 Turbo ACC 并清理冲突 fullconenat 包
  patch-rax3000m-emmc.py: 向官方 ImmortalWrt 25.12.2 注入适配 hanwckf/Kwrt 7 分区不死 U-Boot 的 cmcc_rax3000m-emmc 机型定义、独立 DTS 与 sysupgrade.bin 升级逻辑
  patch-feeds.sh: 执行 feeds update、调用 openwrt-common 公共 feeds 补丁、注入 RAX3000M eMMC 机型并执行 feeds install
  apply-defaults.sh: 调用 openwrt-common 公共默认态注入、安装 94-accel-defaults 并锁定 Filogic Vermagic
  assemble-config.sh: 合成 platform + common-apps + device (+ sfe) 配置并执行 RAX3000M eMMC 正/反向门禁断言
  collect-artifacts.sh: 收集并校验 cmcc_rax3000m-emmc sysupgrade.bin 产物与元数据
  verify-repo.sh: 联动 openwrt-common 门禁并校验本分支语法、YAML、锁版、RAX3000M eMMC 配置、上游锚点烟雾演练与 GEB 同构
protocol: [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
