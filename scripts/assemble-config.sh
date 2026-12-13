#!/usr/bin/env bash
# [INPUT]: 依赖 configs/platforms/*、configs/common/*、configs/devices/*；参数为 <openwrt_dir> <device> [enable_sfe]
# [OUTPUT]: 生成最终 <openwrt_dir>/.config，执行 make defconfig 并做正向必选与反向禁包硬断言
# [POS]: scripts/ 的配置合成与编译前门禁脚本
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

OPENWRT_DIR="$(cd "${1:?Usage: assemble-config.sh <openwrt_dir> <seed-ac2|rax3000m-emmc|x86-64> [true|false]}" && pwd)"
DEVICE="${2:?Usage: assemble-config.sh <openwrt_dir> <seed-ac2|rax3000m-emmc|x86-64> [true|false]}"
ENABLE_SFE="${3:-true}"

case "${DEVICE}" in
  seed-ac2)
    PLATFORM="filogic"
    DEVICE_SYMBOL="CONFIG_TARGET_mediatek_filogic_DEVICE_beeconmini_seed-ac2"
    ;;
  rax3000m-emmc)
    PLATFORM="filogic"
    DEVICE_SYMBOL="CONFIG_TARGET_mediatek_filogic_DEVICE_cmcc_rax3000m-emmc"
    ;;
  x86-64)
    PLATFORM="x86_64"
    DEVICE_SYMBOL="CONFIG_TARGET_x86_64_DEVICE_generic"
    ;;
  *)
    echo "ERROR: 不支持的设备标识: ${DEVICE}" >&2
    exit 1
    ;;
esac

PLATFORM_CFG="${REPO_ROOT}/configs/platforms/${PLATFORM}.config"
COMMON_CFG="${REPO_ROOT}/configs/common/base.config"
DEVICE_CFG="${REPO_ROOT}/configs/devices/${DEVICE}.config"
SFE_CFG="${REPO_ROOT}/configs/common/sfe.config"

for f in "${PLATFORM_CFG}" "${COMMON_CFG}" "${DEVICE_CFG}"; do
  test -f "${f}" || { echo "ERROR: 缺少配置文件 ${f}" >&2; exit 1; }
done

cd "${OPENWRT_DIR}"

{
  cat "${PLATFORM_CFG}"
  echo ""
  cat "${COMMON_CFG}"
  echo ""
  cat "${DEVICE_CFG}"
  if [ "${ENABLE_SFE}" = "true" ]; then
    echo ""
    cat "${SFE_CFG}"
  fi
} > .config

make defconfig

echo "=== 正向必选门禁校验 ==="
REQUIRED_SYMBOLS=(
  "${DEVICE_SYMBOL}"
  "CONFIG_USE_APK"
  "CONFIG_USE_LLVM_HOST"
  "CONFIG_PACKAGE_dnsmasq-full"
  "CONFIG_PACKAGE_luci-app-package-manager"
  "CONFIG_PACKAGE_luci-theme-maofan"
  "CONFIG_PACKAGE_luci-app-maofan"
  "CONFIG_PACKAGE_maofan-data"
  "CONFIG_PACKAGE_maofan-stun"
  "CONFIG_PACKAGE_opensurge"
  "CONFIG_PACKAGE_luci-app-openclash"
  "CONFIG_PACKAGE_kmod-nft-tproxy"
  "CONFIG_PACKAGE_kmod-nf-conntrack-netlink"
  "CONFIG_PACKAGE_luci-app-turboacc"
  "CONFIG_PACKAGE_kmod-nft-fullcone"
  "CONFIG_PACKAGE_kmod-tcp-bbr"
)
if [ "${DEVICE}" = "seed-ac2" ]; then
  REQUIRED_SYMBOLS+=(
    "CONFIG_PACKAGE_bmgsw"
  )
fi
if [ "${ENABLE_SFE}" = "true" ]; then
  REQUIRED_SYMBOLS+=(
    "CONFIG_PACKAGE_kmod-shortcut-fe"
    "CONFIG_PACKAGE_kmod-shortcut-fe-cm"
  )
fi

for sym in "${REQUIRED_SYMBOLS[@]}"; do
  if ! grep -q "^${sym}=y$" .config; then
    echo "ERROR: 必选配置缺失或被裁剪: ${sym}=y" >&2
    exit 1
  fi
done

echo "=== 反向禁包门禁校验 ==="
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
  "CONFIG_RUBY_ENABLE_YJIT"
  "CONFIG_USE_LLVM_BUILD"
)
if [ "${DEVICE}" = "seed-ac2" ]; then
  FORBIDDEN_SYMBOLS+=(
    "CONFIG_PACKAGE_wpad-openssl"
    "CONFIG_PACKAGE_wpad-basic-mbedtls"
    "CONFIG_PACKAGE_hostapd-common"
  )
fi
for sym in "${FORBIDDEN_SYMBOLS[@]}"; do
  if grep -q "^${sym}=y$" .config; then
    echo "ERROR: 已删除包重新渗入最终配置: ${sym}=y" >&2
    exit 1
  fi
done

echo "✓ 配置合成与硬门禁校验通过 (device=${DEVICE}, platform=${PLATFORM}, sfe=${ENABLE_SFE})"
