# CMCC RAX3000M eMMC 固件构建分支 — `25.12-rax3000m-emmc`

> 专用分支，面向 **CMCC RAX3000M eMMC**（MT7981B + MT7976C Wi-Fi 6 + 64G eMMC + hanwckf/Kwrt 7 分区不死 U-Boot，官方 ImmortalWrt v25.12.2 / Linux 6.12.103 / APK）。公共组件统一由 `meotao/openwrt-common` 锁定 SHA 引入。

## 核心特性

- **底层基线**：官方 `immortalwrt/immortalwrt` `v25.12.2` (`4fc16f2`，Linux `6.12.103` / `apk`)
- **机型适配**：构建期通过 `scripts/patch-rax3000m-emmc.py` 注入 `cmcc_rax3000m-emmc` 独立 DTS 与升级逻辑，直接产出 `*-cmcc_rax3000m-emmc-squashfs-sysupgrade.bin`
- **加速引擎**：Linux 6.12 锁版 **Turbo ACC**（软/MTK 硬件流表卸载 + BBR + Fullcone NAT，默认关闭 SFE）
- **默认管理地址**：`192.168.100.1`（覆盖公共仓默认 `192.168.88.1`）
- **公共组件**：`meotao/openwrt-common`（锁定 `COMMON_REF` 40 位 SHA，见 `scripts/versions.env`）

## 本地门禁校验

```bash
bash scripts/verify-repo.sh
```
