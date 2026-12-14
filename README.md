# OpenWrt 多机型固件构建工程 — `openwrt-25.12` 分支（ImmortalWrt 25.12.1 / Linux 6.12 / APK）

> 本分支为 **ImmortalWrt 25.12.1（Linux 6.12.94 + `apk` + BeeconMini 官方用户态 `bmgsw`）** 演进线；生产稳态 24.10.1 基线保留在 `main` 分支。

## 支持设备矩阵

| 设备标识 | 目标平台 | 输出主镜像 | Kernel Vermagic |
| --- | --- | --- | --- |
| `seed-ac2` | `mediatek/filogic` (MT7981B, 无 Wi-Fi, 官方用户态 `bmgsw` v1.1.0) | `*-beeconmini_seed-ac2-squashfs-sysupgrade.bin` | `b5b7729ffbba3ecdd83f339de8fadfb8` |
| `rax3000m-emmc` | `mediatek/filogic` (MT7981B, Wi-Fi 6, 64G eMMC) | `*-cmcc_rax3000m-emmc-squashfs-sysupgrade.bin` | `b5b7729ffbba3ecdd83f339de8fadfb8` |
| `x86-64` | `x86/64` (BIOS + UEFI 双启动) | `*-generic-squashfs-combined-efi.img.gz` 等 | `0413601b1c3f0490e17f340fe09229ea` |

## 核心软件栈

- **源码基线**：`BeeconMini/immortalwrt` `25.12.1` (`974af2e`，Linux `6.12.94` / `apk`)
- **默认主题**：`huladabang/luci-theme-maofan` (`v1.2.0`，原生兼容 25.12+ APK)，首次开机自动激活，构建期修补 `maofan-collector` 权限、`snapshot.uc` conntrack 9s + accounting 15s 缓存、`dashboard.js` 6000ms 轮询、`snapshot.uc`/`collector.uc` 的 MTK PPE 32 位流量计数下溢清洗，并全链路屏蔽版本更新提示与在线覆盖升级
- **双代理共存（二选一启停）**：
  - 主用：自研 `meotao/opensurge-router` `v0.3.1` (`02d24211`)，含 `kmod-nft-tproxy`、`kmod-nf-conntrack-netlink`、`nftables-json`，构建期预集成 4 份 Geodata（`geoip.metadb`、`ASN.mmdb`、`GeoIP.dat`、`GeoSite.dat`，首次 NTP 校时自动刷新 mtime）与 Cats-Team 广告规则（`cats_adrules.mrs`），默认开启分流保护（核心异常断线保护 / 屏蔽海外 QUIC / 国内流量内核直通开，Apple 隐藏 IP 与 WebRTC/STUN 防泄漏关）
  - 备份：`luci-app-openclash` (`0.47.075`)，默认禁用，已按 Aethersailor 主路由方案预配置（Fake-IP 增强、绕过大陆 IPv4/IPv6、testingcf CDN、上游 ISP DNS + 无 Fallback、Meta 并发/统一延迟/GeoIP Dat/嗅探、每日 3:00 GEO/白名单更新）
- **网络加速**：`chenmozhijin/turboacc` Linux `6.12` 锁版（LuCI 菜单精简为 `Turbo ACC`，精确匹配 `firewall4 b6e51575` / `nftables 1.1.6` / `libnftnl 1.3.1`），默认启用软/硬 Flow Offload + BBR + Fullcone NAT，默认关闭 SFE，已移除冲突的 OpenAppFilter
- **其他内置与调优**：`dnsmasq-full`（默认关闭 `dns_redirect` 避免与 TPROXY 撞车）、`rpcd` 超时 90s、`luci-app-package-manager`、`nlbwmon`（Netlink 缓冲调至 2MB 对齐 `rmem_max`）、`system.log_size=256KB`、**KMS 服务器**（`vlmcsd`，默认开启并允许自动激活客户端）、**UPnP IGD 与 PCP/NAT-PMP**（默认启动服务并降级 CGNAT 周期告警日志）、`ttyd`（服务菜单）、`filemanager`、`autoreboot`；完整移除 LuCI LED 配置菜单与视图，内置 `net.core.rmem_max=2MB` 内核缓冲调优，无 Wi-Fi 机型（`seed-ac2`）剥离 `wpad/hostapd`
- **默认网络**：LAN IP `192.168.88.1`（无密码），默认 IPv6 按 Aethersailor 方案 A 自动初始化（PPPoE 主路由）
- **双模软件源加速**：内置 6 个实测可用大陆镜像 + 官方兜底，首次开机预置大陆源并自动清理失效 feed，WAN 联网与 NTP 校时后由 `96-pkg-mirror` 自动并行测速 `packages.adb` 择优写入 `/etc/apk/repositories.d/distfeeds.list`（随时可 SSH 执行 `pkg-select-mirror --dry-run` 或 `pkg-select-mirror --force`）

## 本地门禁校验

```bash
bash scripts/verify-repo.sh
```
