#!/usr/bin/env bash
# [INPUT]: 依赖 scripts/versions.env 中的 OpenSurge Geodata 与广告规则 URL 常量；参数为 <openwrt_dir>
# [OUTPUT]: 下载并校验 4 条 Geodata 与默认广告规则，按 0700/0600 注入 <openwrt_dir>/files/etc/opensurge/
# [POS]: scripts/ 的 OpenSurge 预置数据集成器，由 scripts/apply-defaults.sh 调用以消除首启冷拉死锁
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/versions.env
source "${SCRIPT_DIR}/versions.env"

OPENWRT_DIR="$(cd "${1:?Usage: fetch-opensurge-assets.sh <openwrt_dir>}" && pwd)"

TMP_WORK="$(mktemp -d)"
trap 'rm -rf "${TMP_WORK}"' EXIT

GEODATA_OUT="${OPENWRT_DIR}/files/etc/opensurge/state/geodata"
ADS_OUT="${OPENWRT_DIR}/files/etc/opensurge/ads/builtin"

mkdir -p "${GEODATA_OUT}" "${ADS_OUT}"
chmod 0700 \
  "${OPENWRT_DIR}/files/etc/opensurge" \
  "${OPENWRT_DIR}/files/etc/opensurge/state" \
  "${GEODATA_OUT}" \
  "${OPENWRT_DIR}/files/etc/opensurge/ads" \
  "${ADS_OUT}"

download_and_verify() {
  local name="$1"
  local url="$2"
  local dest="$3"
  local kind="$4"
  local min_bytes="$5"
  local tmp="${TMP_WORK}/${name}"

  echo ">>> 下载预置资产: ${name} <- ${url}"
  curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 15 --max-time 90 "${url}" -o "${tmp}"

  python3 - "${tmp}" "${name}" "${kind}" "${min_bytes}" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
name = sys.argv[2]
kind = sys.argv[3]
min_bytes = int(sys.argv[4])

data = path.read_bytes()
size = len(data)
if size < min_bytes:
    raise SystemExit(f"ERROR: {name} 体积过小 ({size} < {min_bytes} bytes)")

head = data[:128].lstrip().lower()
if head.startswith(b"<html") or head.startswith(b"<!doctype"):
    raise SystemExit(f"ERROR: {name} 返回了 HTML 错误页")

if kind == "mmdb":
    marker = b"\xab\xcd\xefMaxMind.com"
    if marker not in data[-131072:]:
        raise SystemExit(f"ERROR: {name} 缺少合法 MaxMind MMDB 元数据魔数")
elif kind == "mrs":
    if not data.startswith(bytes.fromhex("28b52ffd")):
        raise SystemExit(f"ERROR: {name} 缺少合法 Zstd/MRS 文件头 (28b52ffd)")

print(f"✓ 校验通过: {name} ({size} bytes, kind={kind})")
PY

  install -m 0600 "${tmp}" "${dest}"
}

download_and_verify "geoip.metadb" "${OPENSURGE_GEO_MMDB_URL}" "${GEODATA_OUT}/geoip.metadb" "mmdb" 100000
download_and_verify "ASN.mmdb" "${OPENSURGE_GEO_ASN_URL}" "${GEODATA_OUT}/ASN.mmdb" "mmdb" 100000
download_and_verify "GeoIP.dat" "${OPENSURGE_GEO_IP_URL}" "${GEODATA_OUT}/GeoIP.dat" "dat" 1000000
download_and_verify "GeoSite.dat" "${OPENSURGE_GEO_SITE_URL}" "${GEODATA_OUT}/GeoSite.dat" "dat" 1000000
download_and_verify "cats_adrules.mrs" "${OPENSURGE_ADS_MRS_URL}" "${ADS_OUT}/cats_adrules.mrs" "mrs" 100000

echo "✓ OpenSurge 4 条 Geodata 与默认广告规则预置完成"
