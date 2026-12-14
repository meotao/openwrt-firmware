#!/usr/bin/env bash
# [INPUT]: 依赖 scripts/versions.env、scripts/common-lib.sh、openwrt-common 与 files/etc/{uci-defaults/94-accel-defaults,sysctl.d/99-x86-bbr.conf}；参数为 <openwrt_dir>
# [OUTPUT]: 注入公共默认态与 OpenSurge 预置资产、写入 x86-64 FlowCone/软卸载/BBR 默认态并锁定 x86-64 官方 Vermagic
# [POS]: 25.12-x86-64 分支的固件默认态与 Vermagic 注入器
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/versions.env
source "${SCRIPT_DIR}/versions.env"
# shellcheck source=scripts/common-lib.sh
source "${SCRIPT_DIR}/common-lib.sh"
COMMON_DIR="$(resolve_common_dir "${REPO_ROOT}")"

OPENWRT_DIR="$(cd "${1:?Usage: apply-defaults.sh <openwrt_dir>}" && pwd)"

echo "=== 1. 注入 openwrt-common 公共默认态与 OpenSurge 预置资产 ==="
bash "${COMMON_DIR}/scripts/apply-common-defaults.sh" "${OPENWRT_DIR}"

cd "${OPENWRT_DIR}"

echo "=== 2. 注入 x86-64 FlowCone + 原生 fw4 软卸载 + BBR 默认态 ==="
mkdir -p \
  package/base-files/files/etc/uci-defaults \
  package/base-files/files/etc/sysctl.d
install -m 0755 "${REPO_ROOT}/files/etc/uci-defaults/94-accel-defaults" \
  package/base-files/files/etc/uci-defaults/94-accel-defaults
install -m 0644 "${REPO_ROOT}/files/etc/sysctl.d/99-x86-bbr.conf" \
  package/base-files/files/etc/sysctl.d/99-x86-bbr.conf

echo "=== 3. 锁定 x86-64 平台 vermagic (${VERMAGIC_X86_64}) ==="
printf '%s\n' "${VERMAGIC_X86_64}" > vermagic
if grep -q 'MKHASH.*md5.*\.vermagic' include/kernel-defaults.mk; then
  sed -i \
    's|grep.*\.config\.set.*MKHASH.*md5.*\.vermagic|cp $(TOPDIR)/vermagic $(LINUX_DIR)/.vermagic|' \
    include/kernel-defaults.mk
  echo "✓ kernel-defaults.mk patched (${VERMAGIC_X86_64})"
else
  echo "ERROR: include/kernel-defaults.mk 格式不匹配，无法锁定 vermagic" >&2
  exit 1
fi
