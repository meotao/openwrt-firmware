#!/usr/bin/env bash
# [INPUT]: 参数为 <openwrt_dir> <output_dir>
# [OUTPUT]: 校验并复制 CMCC RAX3000M eMMC sysupgrade.bin 固件镜像、sha256sums 与 config.buildinfo 到 <output_dir>
# [POS]: 25.12-rax3000m-emmc 分支的编译产物收集与非空断言门禁脚本
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

OPENWRT_DIR="$(cd "${1:?Usage: collect-artifacts.sh <openwrt_dir> <output_dir>}" && pwd)"
OUT_DIR="${2:?Usage: collect-artifacts.sh <openwrt_dir> <output_dir>}"

rm -rf "${OUT_DIR}"
mkdir -p "${OUT_DIR}"

TARGET_BIN="${OPENWRT_DIR}/bin/targets/mediatek/filogic"
PRIMARY="$(find "${TARGET_BIN}" -maxdepth 1 -type f -name '*cmcc_rax3000m-emmc*sysupgrade*.bin' -size +0c -print -quit)"
if [ -z "${PRIMARY}" ]; then
  echo "ERROR: 未找到 CMCC RAX3000M eMMC sysupgrade.bin 镜像" >&2
  exit 1
fi
cp -f "${TARGET_BIN}"/*cmcc_rax3000m-emmc* "${OUT_DIR}/"
cp -f "${TARGET_BIN}/sha256sums" "${OUT_DIR}/" 2>/dev/null || true
cp -f "${TARGET_BIN}/config.buildinfo" "${OUT_DIR}/" 2>/dev/null || true

echo "=== 已收集 CMCC RAX3000M eMMC 产物 ==="
ls -lh "${OUT_DIR}/"
