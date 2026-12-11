module: scripts/
level: L2
parent: ../CLAUDE.md
members:
  versions.env: 全仓库唯一版本锚点与分平台 Kernel Vermagic 清单
  integrate-turboacc.sh: 按 KERNEL_PATCHVER 集成锁定提交版 TurboACC，修正内核配置宏并清理 fullconenat 冲突包
  integrate-packages.sh: 集成 MaoFan v1.2.0 四包、通过只读 Deploy Key/Token/本地目录接入 OpenSurge 与 OpenAppFilter
  patch-feeds.sh: 更新 feeds、修补 Rust/OpenClash/libxcrypt/sbwml golang/ttyd 后执行 feeds install
  patch-ttyd-menu.py: 原地修改 luci-app-ttyd 菜单定义，将入口从 system 迁至 services
  apply-defaults.sh: 写入默认 LAN IP、注入 uci-defaults 钩子并按平台锁定 kernel vermagic
  assemble-config.sh: 合并三层配置与可选 SFE，执行 defconfig 与正向必选/反向禁包断言
  collect-artifacts.sh: 按机型收集并校验主固件镜像、引导件、sha256sums 与 config.buildinfo
  verify-repo.sh: 本地与 CI 统一门禁，执行语法、禁包、锁版、Vermagic 与 GEB 分形同构检查
protocol: [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
