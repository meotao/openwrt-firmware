#!/usr/bin/env bash
# [INPUT]: 依赖 configs/{platform,device}.config 与 openwrt-common/configs/{common-apps,private-opensurge}.config；参数为 <openwrt_dir> [enable_opensurge]
# [OUTPUT]: 生成 x86-64 最终 <openwrt_dir>/.config，按 enable_opensurge 叠加 OpenSurge，执行 make defconfig 并做 FlowCone 必选与 TurboACC/禁包反向硬断言
# [POS]: 25.12-x86-64 分支的配置合成与编译前门禁脚本
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/common-lib.sh
source "${SCRIPT_DIR}/common-lib.sh"
COMMON_DIR="$(resolve_common_dir "${REPO_ROOT}")"

OPENWRT_DIR="$(cd "${1:?Usage: assemble-config.sh <openwrt_dir> [true|false]}" && pwd)"
ENABLE_OPENSURGE="${2:-${ENABLE_OPENSURGE:-false}}"
if [ "${ENABLE_OPENSURGE}" != "true" ] && [ "${ENABLE_OPENSURGE}" != "false" ]; then
  echo "ERROR: ENABLE_OPENSURGE 仅支持 true 或 false，当前值: ${ENABLE_OPENSURGE}" >&2
  exit 1
fi

PLATFORM_CFG="${REPO_ROOT}/configs/platform.config"
COMMON_CFG="${COMMON_DIR}/configs/common-apps.config"
PRIVATE_OPENSURGE_CFG="${COMMON_DIR}/configs/private-opensurge.config"
DEVICE_CFG="${REPO_ROOT}/configs/device.config"

for f in "${PLATFORM_CFG}" "${COMMON_CFG}" "${DEVICE_CFG}"; do
  test -f "${f}" || { echo "ERROR: 缺少配置文件 ${f}" >&2; exit 1; }
done
if [ "${ENABLE_OPENSURGE}" = "true" ]; then
  test -f "${PRIVATE_OPENSURGE_CFG}" || { echo "ERROR: 缺少可选 OpenSurge 配置文件 ${PRIVATE_OPENSURGE_CFG}" >&2; exit 1; }
fi

cd "${OPENWRT_DIR}"

{
  cat "${PLATFORM_CFG}"
  echo ""
  cat "${COMMON_CFG}"
  if [ "${ENABLE_OPENSURGE}" = "true" ]; then
    echo ""
    cat "${PRIVATE_OPENSURGE_CFG}"
  fi
  echo ""
  cat "${DEVICE_CFG}"
} > .config

make defconfig

echo "=== 正向必选门禁校验 (x86-64 + FlowCone) ==="
REQUIRED_SYMBOLS=(
  "CONFIG_TARGET_x86_64_DEVICE_generic"
  "CONFIG_USE_APK"
  "CONFIG_USE_LLVM_HOST"
  "CONFIG_PACKAGE_dnsmasq-full"
  "CONFIG_PACKAGE_luci-app-package-manager"
  "CONFIG_PACKAGE_luci-theme-maofan"
  "CONFIG_PACKAGE_luci-app-maofan"
  "CONFIG_PACKAGE_maofan-data"
  "CONFIG_PACKAGE_maofan-stun"
  "CONFIG_PACKAGE_luci-app-openclash"
  "CONFIG_PACKAGE_kmod-nft-tproxy"
  "CONFIG_PACKAGE_kmod-nf-conntrack-netlink"
  "CONFIG_PACKAGE_kmod-nft-offload"
  "CONFIG_PACKAGE_kmod-tcp-bbr"
  "CONFIG_PACKAGE_flowcone"
  "CONFIG_PACKAGE_nat6"
  "CONFIG_PACKAGE_luci-app-flowcone"
  "CONFIG_PACKAGE_kmod-sched-core"
  "CONFIG_PACKAGE_kmod-sched-bpf"
)
if [ "${ENABLE_OPENSURGE}" = "true" ]; then
  REQUIRED_SYMBOLS+=("CONFIG_PACKAGE_opensurge")
fi

for sym in "${REQUIRED_SYMBOLS[@]}"; do
  if ! grep -q "^${sym}=y$" .config; then
    echo "ERROR: 必选配置缺失或被裁剪: ${sym}=y" >&2
    exit 1
  fi
done

echo "=== 反向禁包门禁校验 (禁止 TurboACC / OpenWrt Rust / 已弃用包渗入) ==="
FORBIDDEN_SYMBOLS=(
  "CONFIG_PACKAGE_quickstart"
  "CONFIG_PACKAGE_luci-app-quickstart"
  "CONFIG_PACKAGE_luci-app-adguardhome"
  "CONFIG_PACKAGE_adguardhome"
  "CONFIG_PACKAGE_luci-theme-argon"
  "CONFIG_PACKAGE_luci-app-argon-config"
  "CONFIG_PACKAGE_luci-app-store"
  "CONFIG_PACKAGE_luci-app-oaf"
  "CONFIG_PACKAGE_kmod-oaf"
  "CONFIG_PACKAGE_appfilter"
  "CONFIG_PACKAGE_luci-app-turboacc"
  "CONFIG_PACKAGE_kmod-shortcut-fe"
  "CONFIG_PACKAGE_rust"
  "CONFIG_RUBY_ENABLE_YJIT"
  "CONFIG_USE_LLVM_BUILD"
)
if [ "${ENABLE_OPENSURGE}" != "true" ]; then
  FORBIDDEN_SYMBOLS+=("CONFIG_PACKAGE_opensurge")
fi
for sym in "${FORBIDDEN_SYMBOLS[@]}"; do
  if grep -q "^${sym}=y$" .config; then
    echo "ERROR: 已删除或冲突包重新渗入最终配置: ${sym}=y" >&2
    exit 1
  fi
done

echo "✓ x86-64 (FlowCone) 配置合成与硬门禁校验通过 (opensurge=${ENABLE_OPENSURGE})"
