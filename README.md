# x86-64 Generic 固件构建分支 — `25.12-x86-64`

> 专用分支，面向 **x86-64 软路由 / PVE / KVM / ESXi 虚拟机**（BIOS + UEFI 双启动镜像，官方 ImmortalWrt `v25.12.2` / Linux 6.12.103 / APK）。采用 **零内核补丁 + 原生 `fw4` + FlowCone 0.2.7** 方案，彻底移除 TurboACC，公共组件统一由 `meotao/openwrt-common` 锁定 SHA 引入。

## 核心特性

- **底层基线**：官方 `immortalwrt/immortalwrt` `v25.12.2` (`4fc16f2`，Linux `6.12.103` / `apk`，不打内核流表补丁、不替换 `fw4`/`nftables`)
- **加速与 NAT**：
  - **FlowCone `0.2.7`**（基于 eBPF TCX 的双栈 UDP Full-Cone NAT，默认启用 IPv4、自动探测 WAN/PPPoE 接口、IPv6 默认关闭以保持原生 PD 直通）
  - **原生 `fw4` 软件流表卸载**（默认 `flow_offloading='1'`、`flow_offloading_hw='0'`、`nat6='0'`）
  - **原生 TCP BBR**（`kmod-tcp-bbr` + `99-x86-bbr.conf`）
- **公共组件**：`meotao/openwrt-common`（锁定 `COMMON_REF` 40 位 SHA，见 `scripts/versions.env`）

## 本地门禁校验

```bash
bash scripts/verify-repo.sh
```
