# OpenWrt 多机型固件构建工程（ImmortalWrt 24.10.1 + OpenSurge + OpenClash + MaoFan + TurboACC）

基于 [meotao/Beeconmini-seed-ac2](https://github.com/meotao/Beeconmini-seed-ac2) 升级重构的通用多机型 OpenWrt 固件构建工程。

## 支持设备矩阵

| 设备标识 | 目标平台 | 输出主镜像 | Kernel Vermagic | 阶段定位 |
| --- | --- | --- | --- | --- |
| `seed-ac2` | `mediatek/filogic` (MT7981B, 无 Wi-Fi, RTL8373 + PoE) | `*-beeconmini_seed-ac2-squashfs-sysupgrade.bin` | `f2c63d42896f12da2b55f2c2b626e7be` | 阶段一默认构建 |
| `rax3000m-emmc` | `mediatek/filogic` (MT7981B, Wi-Fi 6, 64G eMMC) | `*-cmcc_rax3000m-squashfs-sysupgrade.itb` + eMMC 引导件 | `f2c63d42896f12da2b55f2c2b626e7be` | 阶段二扩展 |
| `x86-64` | `x86/64` (BIOS + UEFI 双启动) | `*-generic-squashfs-combined-efi.img.gz` 等 | `a99af258b23725bab7a4c5448b90efca` | 阶段二扩展 |

## 核心软件栈

- **源码基线**：`BeeconMini/immortalwrt` (`9d076a1`，ImmortalWrt 24.10.1 / Linux 6.6.86)
- **默认主题**：`huladabang/luci-theme-maofan` (`v1.2.0`，含 `luci-theme-maofan`、`luci-app-maofan`、`maofan-data`、`maofan-stun`)，首次开机自动激活
- **双代理共存（二选一启停）**：
  - 主用：自研 `meotao/opensurge-router` (`v0.1.1`)，含 `kmod-nft-tproxy`、`kmod-nf-conntrack-netlink`、`nftables-json`
  - 备份：`luci-app-openclash`（已剔除 `shadowsocks-rust` 依赖，首次开机默认与 OpenSurge 同为关闭态，运行时仅启动其一）
- **网络加速**：`chenmozhijin/turboacc` **2026-04 编译通过锁版**（`LUCI=2846e3eb85258ac9783d34ee6dda3e8e0644555c`，`PACKAGE=a82479aaebb34c90134d66be2200a9dd50f469fb`）
- **其他内置**：`dnsmasq-full`、OpenAppFilter (`OAF`)、`nlbwmon`、`vlmcsd`、`ttyd`（移入服务菜单）、`filemanager`、`autoreboot`
- **默认网络**：LAN IP `192.168.88.1`，无密码
- **软件源加速**：内置 6 个实测可用中国大陆镜像（VSean、CERNET、USTC、NJU、PKU、SJTU）+ 官方源兜底；首次开机预置大陆源，WAN 联网后由 `96-opkg-mirror` 后台并行测速并自动切换最快 HTTP 200 源（随时可 SSH 执行 `opkg-select-mirror --dry-run` 或 `opkg-select-mirror --force`）

## 默认 IPv6 策略（Aethersailor 方案 A）

首次启动由 `files/etc/uci-defaults/92-ipv6-defaults` 自动写入：

- **dnsmasq**：`filter_aaaa='0'`，允许通过 IPv4 DNS 通道返回 AAAA 记录。
- **WAN 接口（方案 A）**：删除旧 `wan6`，设置 `network.wan.ipv6='auto'` 与 `delegate='1'`，禁用 `dhcp.wan` 全部 IPv6 服务；切为 PPPoE 拨号后自动拉起 `wan_6` 获取运营商 PD 前缀（若为非拨号 DHCP 上联环境，按文档方案 B 新建 `wan6` 即可）。
- **LAN 接口**：`ip6assign='60'`、`ip6ifaceid='eui64'`；`dhcp.lan` 设为纯 SLAAC（`ra='server'`、`ra_slaac='1'`、`dhcpv6='disabled'`、`ndp='disabled'`、`dns_service='0'`、`ra_flags='none'`），不通告 IPv6 DNS，确保客户端 DNS 请求统一走 IPv4 进入 OpenSurge / OpenClash 分流链路。

## OpenSurge 私有仓库免切可见性拉取

- **默认方案（已启用）**：已为 `meotao/opensurge-router` 绑定单仓只读 SSH Deploy Key（无写权限、仅限单仓），并将私钥存入本仓 Actions Secret `OPENSURGE_DEPLOY_KEY`。`opensurge-router` 全程保持 **Private** 即可随时触发云端构建。
- **备选方案**：亦可配置只读 Fine-grained PAT `OPENSURGE_REPO_TOKEN`，或本地编译时设置 `OPENSURGE_LOCAL_DIR=/Volumes/data/cindy/opensurge-router`。

## 本地门禁校验

```bash
bash scripts/verify-repo.sh
```
