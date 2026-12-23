# CMCC RAX3000M eMMC 固件构建分支 — `25.12-rax3000m-emmc`

> 专用分支，面向 **CMCC RAX3000M eMMC**（MT7981B + MT7976C Wi-Fi 6 + 64G eMMC + hanwckf/Kwrt 7 分区不死 U-Boot，官方 ImmortalWrt v25.12.2 / Linux 6.12.103 / APK）。公共组件统一由 `meotao/openwrt-common` 锁定 SHA 引入。

## 核心特性

- **底层基线**：官方 `immortalwrt/immortalwrt` `v25.12.2` (`4fc16f29`，Linux `6.12.103` / `apk`)，合并官方内核配置基线自然命中 Filogic vermagic 并通过 7 道 fail-closed 内核 ABI 门禁，支持在线安全安装官方 `kmods`
- **机型适配**：构建期通过 `scripts/patch-rax3000m-emmc.py` 注入 `cmcc_rax3000m-emmc` 独立 DTS 与升级逻辑，直接产出 `*-cmcc_rax3000m-emmc-squashfs-sysupgrade.bin`
- **加速引擎**：Linux 6.12 锁版 **Turbo ACC**（方案 2 修订版：纯软件流表卸载 `sw_flow=1/hw_flow=0` + BBR + 带 020 永不占槽补丁的官方 `fullconenat-nft r100`；禁用 SFE）
- **代理与规则**：内置自研 **OpenFlow** 透明代理网关（原版 Mihomo + Tailscale + 3 条自有广告与隐私防护规则）+ **OpenClash** 备选共存
- **UPnP 策略**：默认标准安全策略 `default_safe`（全网段放行高端口 + 置顶拒绝 PCDN 端口）
- **默认管理地址**：`192.168.100.1`（覆盖公共仓默认 `192.168.88.1`）
- **公共组件**：`meotao/openwrt-common`（锁定 `COMMON_REF` 40 位 SHA，见 `scripts/versions.env`）

## 本地门禁校验

```bash
bash scripts/verify-repo.sh
```
