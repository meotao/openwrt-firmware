module: scripts/
level: L2
parent: ../CLAUDE.md
members:
  versions.env: 全仓库唯一版本锚点、OpenSurge 预置资产 URL 与分平台 Kernel Vermagic 清单
  integrate-turboacc.sh: 按 KERNEL_PATCHVER 集成锁定提交版 TurboACC，修正内核配置宏并清理 fullconenat 冲突包
  integrate-packages.sh: 集成 MaoFan v1.2.0 四包（并调用 patch-maofan.py）与通过只读 Deploy Key/Token/本地目录接入 OpenSurge v0.2.0
  patch-maofan.py: 修复 maofan-collector 0755 权限；优化 snapshot.uc conntrack 9s 缓存与 nlbw accounting 15s 缓存；在 snapshot.uc 与 collector.uc 清洗 MTK PPE 32 位流量计数下溢
  fetch-opensurge-assets.sh: 下载并校验 4 份 OpenSurge Geodata 与默认广告规则，按 0700/0600 注入根文件系统覆盖层
  patch-feeds.sh: 更新 feeds、修补 Rust/OpenClash/libxcrypt/sbwml golang/ttyd 后执行 feeds install
  patch-ttyd-menu.py: 原地修改 luci-app-ttyd 菜单定义，将入口从 system 迁至 services
  apply-defaults.sh: 写入默认 LAN IP、注入 uci-defaults/sysctl/hotplug 钩子、调用 fetch-opensurge-assets.sh 并按平台锁定 kernel vermagic
  assemble-config.sh: 合并三层配置与可选 SFE，执行 defconfig 与正向必选/反向禁包（含 OAF 与 AC2 无 Wi-Fi 剥离）断言
  collect-artifacts.sh: 按机型收集并校验主固件镜像、引导件、sha256sums 与 config.buildinfo
  verify-repo.sh: 本地与 CI 统一门禁，执行语法、禁包、锁版、Vermagic、调优配置与 GEB 分形同构检查
protocol: [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
