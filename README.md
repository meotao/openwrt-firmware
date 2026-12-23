# x86-64 Generic 固件构建分支 — `25.12-x86-64`

> 专用分支，面向 **x86-64 软路由 / PVE / KVM / ESXi 虚拟机**（BIOS + UEFI 双启动镜像，官方 ImmortalWrt `v25.12.2` / Linux 6.12.103 / APK）。采用 **零内核补丁 + 原生 `fw4` + FlowCone 0.2.7** 方案，彻底移除 TurboACC，公共组件统一由 `meotao/openwrt-common` 锁定 SHA 引入。

## 核心特性

- **底层基线**：官方 `immortalwrt/immortalwrt` `v25.12.2` (`4fc16f29`，Linux `6.12.103` / `apk`，零内核补丁、合并官方内核配置基线自然命中 x86-64 vermagic 并通过同版 pahole 内核 ABI 门禁，支持在线安全安装官方 `kmods`)
- **加速与 NAT**：
  - **FlowCone `0.2.7`**（基于 eBPF TCX 的双栈 UDP Full-Cone NAT，默认启用 IPv4、自动探测 WAN/PPPoE 接口、IPv6 默认关闭以保持原生 PD 直通）
  - **原生 `fw4` 软件流表卸载**（默认 `flow_offloading='1'`、`flow_offloading_hw='0'`、`nat6='0'`）
  - **原生 TCP BBR**（`kmod-tcp-bbr` + `99-x86-bbr.conf`）
- **代理与规则**：内置自研 **OpenFlow** 透明代理网关（原版 Mihomo + Tailscale + 3 条自有广告与隐私防护规则）+ **OpenClash** 备选共存
- **UPnP 策略**：默认标准安全策略 `default_safe`（全网段放行高端口 + 置顶拒绝 PCDN 端口）
- **公共组件**：`meotao/openwrt-common`（锁定 `COMMON_REF` 40 位 SHA，见 `scripts/versions.env`）

## 本地门禁校验

```bash
bash scripts/verify-repo.sh
```
