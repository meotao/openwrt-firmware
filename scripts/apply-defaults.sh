#!/usr/bin/env bash
# [INPUT]: 依赖 scripts/versions.env、scripts/fetch-opensurge-assets.sh 与 files/；参数为 <openwrt_dir> <platform: filogic|x86_64>
# [OUTPUT]: 写入默认 LAN IP、注入 uci-defaults / sysctl / 双模选源与 NTP 钩子 / OpenSurge 预置数据，并锁定平台 vermagic
# [POS]: scripts/ 的固件默认态注入器，严禁跨平台混用 vermagic
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/versions.env
source "${SCRIPT_DIR}/versions.env"

OPENWRT_DIR="$(cd "${1:?Usage: apply-defaults.sh <openwrt_dir> <filogic|x86_64>}" && pwd)"
PLATFORM="${2:?Usage: apply-defaults.sh <openwrt_dir> <filogic|x86_64>}"

case "${PLATFORM}" in
  filogic)
    VERMAGIC="${VERMAGIC_MEDIATEK_FILOGIC}"
    ;;
  x86_64)
    VERMAGIC="${VERMAGIC_X86_64}"
    ;;
  *)
    echo "ERROR: 不支持的平台标识: ${PLATFORM}（仅允许 filogic | x86_64）" >&2
    exit 1
    ;;
esac

cd "${OPENWRT_DIR}"

echo "=== 1. 修改默认 LAN IP -> ${DEFAULT_LAN_IP} ==="
sed -i "s/192\.168\.1\.1/${DEFAULT_LAN_IP}/g" package/base-files/files/bin/config_generate
grep -q "${DEFAULT_LAN_IP}" package/base-files/files/bin/config_generate

echo "=== 2. 注入 uci-defaults、sysctl、双模自动选源与 NTP 补选源钩子 ==="
mkdir -p \
  package/base-files/files/etc/uci-defaults \
  package/base-files/files/etc/sysctl.d \
  package/base-files/files/etc/hotplug.d/iface \
  package/base-files/files/etc/hotplug.d/ntp \
  package/base-files/files/usr/sbin

install -m 0755 "${REPO_ROOT}/files/etc/uci-defaults/90-default-theme" \
  package/base-files/files/etc/uci-defaults/90-default-theme
install -m 0755 "${REPO_ROOT}/files/etc/uci-defaults/91-uhttpd-upload-fix" \
  package/base-files/files/etc/uci-defaults/91-uhttpd-upload-fix
install -m 0755 "${REPO_ROOT}/files/etc/uci-defaults/92-ipv6-defaults" \
  package/base-files/files/etc/uci-defaults/92-ipv6-defaults
install -m 0755 "${REPO_ROOT}/files/etc/uci-defaults/93-pkg-mirror" \
  package/base-files/files/etc/uci-defaults/93-pkg-mirror
install -m 0755 "${REPO_ROOT}/files/etc/uci-defaults/94-proxy-coexistence" \
  package/base-files/files/etc/uci-defaults/94-proxy-coexistence
install -m 0755 "${REPO_ROOT}/files/etc/uci-defaults/95-openclash-aethersailor" \
  package/base-files/files/etc/uci-defaults/95-openclash-aethersailor
install -m 0755 "${REPO_ROOT}/files/etc/uci-defaults/96-services-defaults" \
  package/base-files/files/etc/uci-defaults/96-services-defaults
install -m 0644 "${REPO_ROOT}/files/etc/sysctl.d/99-router-tuning.conf" \
  package/base-files/files/etc/sysctl.d/99-router-tuning.conf
install -m 0644 "${REPO_ROOT}/files/etc/pkg-mirrors.list" \
  package/base-files/files/etc/pkg-mirrors.list
install -m 0755 "${REPO_ROOT}/files/etc/hotplug.d/iface/96-pkg-mirror" \
  package/base-files/files/etc/hotplug.d/iface/96-pkg-mirror
install -m 0755 "${REPO_ROOT}/files/etc/hotplug.d/ntp/96-pkg-mirror" \
  package/base-files/files/etc/hotplug.d/ntp/96-pkg-mirror
install -m 0755 "${REPO_ROOT}/files/etc/hotplug.d/ntp/97-opensurge-geodata-mtime" \
  package/base-files/files/etc/hotplug.d/ntp/97-opensurge-geodata-mtime
install -m 0755 "${REPO_ROOT}/files/usr/sbin/pkg-select-mirror" \
  package/base-files/files/usr/sbin/pkg-select-mirror

echo "=== 2.5 预下载并集成 OpenSurge 4 条 Geodata 与默认广告规则 ==="
bash "${SCRIPT_DIR}/fetch-opensurge-assets.sh" "${OPENWRT_DIR}"

echo "=== 3. 锁定平台 vermagic (${PLATFORM}: ${VERMAGIC}) ==="
printf '%s\n' "${VERMAGIC}" > vermagic
if grep -q 'MKHASH.*md5.*\.vermagic' include/kernel-defaults.mk; then
  sed -i \
    's|grep.*\.config\.set.*MKHASH.*md5.*\.vermagic|cp $(TOPDIR)/vermagic $(LINUX_DIR)/.vermagic|' \
    include/kernel-defaults.mk
  echo "✓ kernel-defaults.mk patched (${VERMAGIC})"
else
  echo "ERROR: include/kernel-defaults.mk 格式不匹配，无法锁定 vermagic" >&2
  exit 1
fi
