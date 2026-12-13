module: scripts/
level: L2
parent: ../CLAUDE.md
members:
  versions.env: 全仓库唯一版本锚点、OpenSurge 预置资产 URL 与分平台 Kernel Vermagic 清单
  integrate-turboacc.sh: 按 KERNEL_PATCHVER 集成锁定提交版 TurboACC，精简中文标签为 Turbo ACC，修正内核配置宏并清理 fullconenat 冲突包
  integrate-packages.sh: 集成 MaoFan v1.2.0 四包（并调用 patch-maofan.py）与通过只读 Deploy Key/Token/本地目录接入 OpenSurge，并预置默认分流保护（断线保护/禁海外 QUIC/国内内核直通开，Apple 隐藏 IP/WebRTC 关）
  patch-maofan.py: 修复 maofan-collector 0755 权限；优化 snapshot.uc conntrack 9s + accounting 15s 缓存；双端清洗 MTK PPE 32 位流量计数下溢；将 dashboard.js 轮询调为 6000ms；全链路屏蔽版本更新提醒与在线覆盖升级
  fetch-opensurge-assets.sh: 下载并校验 4 份 OpenSurge Geodata 与默认广告规则，按 0700/0600 注入根文件系统覆盖层
  patch-feeds.sh: 更新 feeds、修补 Rust/OpenClash/libxcrypt/sbwml golang/ttyd 菜单/vlmcsd 改名为 KMS 服务器、降级 miniupnpd CGNAT 告警日志、调用 patch-remove-leds.py 移除 LuCI LED 配置并调用 patch-rax3000m-emmc.py 注入 RAX3000M eMMC (.bin) 机型后执行 feeds install
  patch-ttyd-menu.py: 原地修改 luci-app-ttyd 菜单定义，将入口从 system 迁至 services
  patch-remove-leds.py: 原地移除 luci-mod-system 的 LED 配置菜单入口（admin/system/leds）、前端视图（leds.js 与 led-trigger/）与 getLEDs ACL
  patch-rax3000m-emmc.py: 向 ImmortalWrt 25.12.1 注入适配 hanwckf/Kwrt 7 分区不死 U-Boot 的 cmcc_rax3000m-emmc 机型定义、独立 DTS 与 sysupgrade.bin 升级逻辑
  apply-defaults.sh: 写入默认 LAN IP、注入 uci-defaults/sysctl/hotplug 钩子、调用 fetch-opensurge-assets.sh 并按平台锁定 kernel vermagic
  assemble-config.sh: 合并三层配置与可选 SFE，执行 defconfig 与正向必选/反向禁包（含 OAF 与 AC2 无 Wi-Fi 剥离）断言
  collect-artifacts.sh: 按机型收集并校验主固件镜像、引导件、sha256sums 与 config.buildinfo
  verify-repo.sh: 本地与 CI 统一门禁，执行语法、禁包、锁版、Vermagic、调优配置与 GEB 分形同构检查
protocol: [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
