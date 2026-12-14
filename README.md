# CMCC RAX3000M eMMC 固件构建分支 — `25.12-rax3000m-emmc`

> 专用分支，面向 **CMCC RAX3000M eMMC**（MT7981B + MT7976C Wi-Fi 6 + 64G eMMC + hanwckf/Kwrt 7 分区不死 U-Boot，ImmortalWrt 25.12.1 / Linux 6.12.94 / APK）。公共组件统一由 `meotao/openwrt-common` 锁定 SHA 引入。

## 核心特性

- **底层基线**：`BeeconMini/immortalwrt` `25.12.1` (`974af2e`，Linux `6.12.94` / `apk`)
- **机型适配**：构建期通过 `scripts/patch-rax3000m-emmc.py` 注入 `cmcc_rax3000m-emmc` 独立 DTS 与升级逻辑，直接产出 `*-cmcc_rax3000m-emmc-squashfs-sysupgrade.bin`
- **加速引擎**：Linux 6.12 锁版 **Turbo ACC**（软/MTK 硬件流表卸载 + BBR + Fullcone NAT，默认关闭 SFE）
- **公共组件**：`meotao/openwrt-common`（锁定 `COMMON_REF` 40 位 SHA，见 `scripts/versions.env`）

## 本地门禁校验

```bash
bash scripts/verify-repo.sh
```
