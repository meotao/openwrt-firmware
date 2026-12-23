module: scripts/
level: L2
parent: ../CLAUDE.md
members:
  versions.env: RAX3000M eMMC 分支版本锚点（COMMON_REF / 官方 ImmortalWrt 25.12.2 / TurboACC 6.12 / Filogic Vermagic）
  common-lib.sh: 公共仓路径解析、vermagic 复算与通用内核树纯净度断言辅助库
  integrate-turboacc.sh: 集成锁定提交版 TurboACC 6.12（禁用 SFE、移除 952 补丁、改用带 020 永不占槽补丁的官方 fullconenat-nft r100、精简中文菜单名为 Turbo ACC）
  patch-firewall-turboacc-ssot.py: 将 luci-app-firewall 的软件/硬件流卸载与 FullCone 项收口为只读展示，统一以 Turbo ACC 为单一真相源
  patch-rax3000m-emmc.py: 向官方 ImmortalWrt 25.12.2 注入适配 hanwckf/Kwrt 7 分区不死 U-Boot 的 cmcc_rax3000m-emmc 机型定义、独立 DTS 与 sysupgrade.bin 升级逻辑
  patch-feeds.sh: 执行 feeds update、调用 openwrt-common 公共 feeds 补丁、修补 luci-app-firewall 单一真相源、注入 RAX3000M eMMC 机型并执行 feeds install
  apply-defaults.sh: 调用 openwrt-common 公共默认态注入（透传 192.168.100.1）、安装 94-accel-defaults 并合并官方内核配置基线以自然生成 Filogic Vermagic
  assemble-config.sh: 合成 platform + common-apps (+ private-openflow) + device 配置、执行必选/禁包与 15 项 BTF 断言，并运行编译前内核 ABI 门禁 2
  abi_gate.py: 内核 ABI 逐项比对工具（config / types / symvers，fail-closed）
  verify-kernel-abi.sh: 内核 ABI 门禁入口（prebuild 门禁 2；postbuild 门禁 2～7）
  collect-artifacts.sh: 收集并校验 cmcc_rax3000m-emmc sysupgrade.bin 产物与元数据
  verify-repo.sh: 联动 openwrt-common 门禁并校验本分支语法、YAML、锁版、门禁 1、RAX3000M eMMC 配置、ABI 离线自测、上游锚点烟雾演练与 GEB 同构
protocol: [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
