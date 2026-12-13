#!/usr/bin/env bash
# [INPUT]: 参数为 <openwrt_dir> <device> <output_dir>
# [OUTPUT]: 按机型校验并复制主固件镜像、引导产物、sha256sums 与 config.buildinfo 到 <output_dir>
# [POS]: scripts/ 的编译产物收集与非空断言门禁脚本
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

OPENWRT_DIR="$(cd "${1:?Usage: collect-artifacts.sh <openwrt_dir> <seed-ac2|rax3000m-emmc|x86-64> <output_dir>}" && pwd)"
DEVICE="${2:?Usage: collect-artifacts.sh <openwrt_dir> <seed-ac2|rax3000m-emmc|x86-64> <output_dir>}"
OUT_DIR="${3:?Usage: collect-artifacts.sh <openwrt_dir> <seed-ac2|rax3000m-emmc|x86-64> <output_dir>}"

rm -rf "${OUT_DIR}"
mkdir -p "${OUT_DIR}"

case "${DEVICE}" in
  seed-ac2)
    TARGET_BIN="${OPENWRT_DIR}/bin/targets/mediatek/filogic"
    PRIMARY="$(find "${TARGET_BIN}" -maxdepth 1 -type f -name '*beeconmini_seed-ac2*sysupgrade*.bin' -size +0c -print -quit)"
    if [ -z "${PRIMARY}" ]; then
      echo "ERROR: 未找到 SEED AC2 固件镜像" >&2
      exit 1
    fi
    cp -f "${TARGET_BIN}"/*beeconmini_seed-ac2* "${OUT_DIR}/"
    ;;
  rax3000m-emmc)
    TARGET_BIN="${OPENWRT_DIR}/bin/targets/mediatek/filogic"
    PRIMARY="$(find "${TARGET_BIN}" -maxdepth 1 -type f -name '*cmcc_rax3000m-emmc*sysupgrade*.bin' -size +0c -print -quit)"
    if [ -z "${PRIMARY}" ]; then
      echo "ERROR: 未找到 CMCC RAX3000M eMMC sysupgrade.bin 镜像" >&2
      exit 1
    fi
    cp -f "${TARGET_BIN}"/*cmcc_rax3000m-emmc* "${OUT_DIR}/"
    ;;
  x86-64)
    TARGET_BIN="${OPENWRT_DIR}/bin/targets/x86/64"
    PRIMARY="$(find "${TARGET_BIN}" -maxdepth 1 -type f -name '*combined-efi*.img.gz' -size +0c -print -quit)"
    if [ -z "${PRIMARY}" ]; then
      echo "ERROR: 未找到 x86-64 combined-efi.img.gz 镜像" >&2
      exit 1
    fi
    cp -f "${TARGET_BIN}"/*generic*combined*.img.gz "${OUT_DIR}/"
    cp -f "${TARGET_BIN}"/*generic*.manifest "${OUT_DIR}/" 2>/dev/null || true
    ;;
  *)
    echo "ERROR: 不支持的设备标识: ${DEVICE}" >&2
    exit 1
    ;;
esac

cp -f "${TARGET_BIN}/sha256sums" "${OUT_DIR}/" 2>/dev/null || true
cp -f "${TARGET_BIN}/config.buildinfo" "${OUT_DIR}/" 2>/dev/null || true

echo "=== 已收集 ${DEVICE} 产物 ==="
ls -lh "${OUT_DIR}/"
