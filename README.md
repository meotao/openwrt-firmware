# OpenWrt 多机型固件构建工程 — `openwrt-25.12` 分支（ImmortalWrt 25.12.1 / Linux 6.12 / APK）

> 本分支为 **ImmortalWrt 25.12.1（Linux 6.12.94 + `apk` + BeeconMini 官方用户态 `bmgsw`）** 演进线；生产稳态 24.10.1 基线保留在 `main` 分支。

## 支持设备矩阵

| 设备标识 | 目标平台 | 输出主镜像 | Kernel Vermagic |
| --- | --- | --- | --- |
| `seed-ac2` | `mediatek/filogic` (MT7981B, 无 Wi-Fi, 官方用户态 `bmgsw` v1.1.0) | `*-beeconmini_seed-ac2-squashfs-sysupgrade.bin` | `b5b7729ffbba3ecdd83f339de8fadfb8` |
| `rax3000m-emmc` | `mediatek/filogic` (MT7981B, Wi-Fi 6, 64G eMMC) | `*-cmcc_rax3000m-squashfs-sysupgrade.itb` + eMMC 引导件 | `b5b7729ffbba3ecdd83f339de8fadfb8` |
| `x86-64` | `x86/64` (BIOS + UEFI 双启动) | `*-generic-squashfs-combined-efi.img.gz` 等 | `0413601b1c3f0490e17f340fe09229ea` |

## 核心软件栈

- **源码基线**：`BeeconMini/immortalwrt` `25.12.1` (`974af2e`，Linux `6.12.94` / `apk`)
- **默认主题**：`huladabang/luci-theme-maofan` (`v1.2.0`，原生兼容 25.12+ APK)，首次开机自动激活
- **双代理共存（二选一启停）**：
  - 主用：自研 `meotao/opensurge-router` (`v0.1.1`)，含 `kmod-nft-tproxy`、`kmod-nf-conntrack-netlink`、`nftables-json`
  - 备份：`luci-app-openclash` (`0.47.075`)
- **网络加速**：`chenmozhijin/turboacc` Linux `6.12` 锁版（精确匹配 `firewall4 b6e51575` / `nftables 1.1.6` / `libnftnl 1.3.1`）
- **其他内置**：`dnsmasq-full`、`luci-app-package-manager`、OpenAppFilter (`OAF`)、`nlbwmon`、`vlmcsd`、`ttyd`（服务菜单）、`iStore`、`filemanager`、`autoreboot`
- **默认网络**：LAN IP `192.168.88.1`（无密码），默认 IPv6 按 Aethersailor 方案 A 自动初始化（PPPoE 主路由）
- **双模软件源加速**：内置 6 个实测可用大陆镜像 + 官方兜底，首次开机预置大陆源，WAN 联网后由 `96-pkg-mirror` 自动并行测速 `packages.adb` 择优写入 `/etc/apk/repositories.d/distfeeds.list`（随时可 SSH 执行 `pkg-select-mirror --dry-run` 或 `pkg-select-mirror --force`）

## 本地门禁校验

```bash
bash scripts/verify-repo.sh
```
