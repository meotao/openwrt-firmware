module: scripts/
level: L2
parent: ../CLAUDE.md
members:
  versions.env: x86-64 分支版本锚点（COMMON_REF / 官方 ImmortalWrt v25.12.2 / FlowCone 0.2.7 / x86-64 Vermagic）
  common-lib.sh: 公共仓路径解析辅助函数（COMMON_LOCAL_DIR -> common/ -> ../openwrt-common）
  integrate-flowcone.sh: 锁定检出 FlowCone 0.2.7，注入 flowcone/nat6/luci-app-flowcone 与内联 Rust/eBPF 源码树
  patch-feeds.sh: 执行 feeds update、调用 openwrt-common 公共 feeds 补丁、注入 qemu-ga 无通道静默保护并执行 feeds install
  apply-defaults.sh: 调用 openwrt-common 公共默认态注入、安装 94-accel-defaults 与 99-x86-bbr.conf 并锁定 x86-64 Vermagic
  assemble-config.sh: 合成 platform + common-apps + device 配置并执行 FlowCone 必选与零 TurboACC 反向门禁断言
  collect-artifacts.sh: 收集并校验 x86-64 combined-efi / combined 镜像与元数据
  smoke-test-qemu.py: 启动 QEMU (KVM/TCG) 挂双网卡执行内核、FlowCone eBPF TCX、MaoFan、OpenSurge、kmods、qemu-ga 与 LuCI HTTP 自动冒烟门禁
  verify-repo.sh: 联动 openwrt-common 门禁并校验本分支语法、YAML、FlowCone 锁版、零 TurboACC 纯净度、上游锚点烟雾与 GEB 同构
protocol: [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
