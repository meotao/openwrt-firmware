#!/usr/bin/env bash
# [INPUT]: 依赖 scripts/versions.env、scripts/common-lib.sh、openwrt-common、configs/kernel/official-25.12.2-filogic.config.set 与 files/etc/uci-defaults/94-accel-defaults；参数为 <openwrt_dir>
# [OUTPUT]: 注入公共默认态（透传 192.168.100.1）、写入 RAX3000M eMMC TurboACC 方案 2 加速钩子，并合并官方内核配置基线以自然生成 Filogic vermagic
# [POS]: 25.12-rax3000m-emmc 分支的固件默认态与官方内核配置注入器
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

echo "=== 1. 注入 openwrt-common 公共默认态 (LAN IP: ${DEFAULT_LAN_IP}) ==="
DEFAULT_LAN_IP="${DEFAULT_LAN_IP}" bash "${COMMON_DIR}/scripts/apply-common-defaults.sh" "${OPENWRT_DIR}"
grep -qF "${DEFAULT_LAN_IP}" "${OPENWRT_DIR}/package/base-files/files/bin/config_generate"

cd "${OPENWRT_DIR}"

echo "=== 2. 注入 RAX3000M eMMC TurboACC 方案 2 加速默认态 ==="
mkdir -p package/base-files/files/etc/uci-defaults
install -m 0755 "${REPO_ROOT}/files/etc/uci-defaults/94-accel-defaults" \
  package/base-files/files/etc/uci-defaults/94-accel-defaults

echo "=== 3. 合并官方内核配置基线，自然生成 Filogic vermagic (${VERMAGIC_MEDIATEK_FILOGIC}) ==="
KERNEL_SET="${REPO_ROOT}/configs/kernel/official-25.12.2-filogic.config.set"
[ -s "${KERNEL_SET}" ] || { echo "ERROR: 缺少官方内核配置基线: ${KERNEL_SET}" >&2; exit 1; }
KERNEL_SET_MD5="$(config_set_vermagic "${KERNEL_SET}")"
if [ "${KERNEL_SET_MD5}" != "${VERMAGIC_MEDIATEK_FILOGIC}" ]; then
  echo "ERROR: 官方内核配置基线损坏: ${KERNEL_SET_MD5} != ${VERMAGIC_MEDIATEK_FILOGIC}" >&2
  exit 1
fi
install -m 0644 "${KERNEL_SET}" official-kernel.config
python3 - include/kernel-defaults.mk <<'PY'
import sys
from pathlib import Path

# 必须晚于 CONFIG_KERNEL_* 追加、早于包 KCONFIG 合并，否则官方值会被 OpenWrt 默认项覆盖
path = Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
anchor = "\t$(SCRIPT_DIR)/package-metadata.pl kconfig $(TMP_DIR)/.packageinfo"
inject = "\tcat $(TOPDIR)/official-kernel.config >> $(LINUX_DIR)/.config.target\n"
if text.count(anchor) != 1:
    raise SystemExit(f"ERROR: {path} 的 package-metadata.pl kconfig 锚点数量异常: {text.count(anchor)}")
if inject in text:
    if inject + anchor not in text or text.count(inject) != 1:
        raise SystemExit(f"ERROR: {path} 的官方内核配置注入位置异常")
else:
    path.write_text(text.replace(anchor, inject + anchor), encoding="utf-8")
PY
echo "✓ 已注入官方内核配置基线，vermagic 由上游规则自然计算"
