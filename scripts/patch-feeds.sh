#!/usr/bin/env bash
# [INPUT]: 依赖 scripts/common-lib.sh 与 openwrt-common/scripts/patch-common-feeds.sh；参数为 <openwrt_dir>
# [OUTPUT]: 更新 feeds、应用公共 feeds 补丁、为 qemu-ga.init 注入 virtio-serial 通道存在保护后执行 feeds install
# [POS]: 25.12-x86-64 分支的 feeds 更新与修补入口
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/common-lib.sh
source "${SCRIPT_DIR}/common-lib.sh"
COMMON_DIR="$(resolve_common_dir "${REPO_ROOT}")"

OPENWRT_DIR="$(cd "${1:?Usage: patch-feeds.sh <openwrt_dir>}" && pwd)"
cd "${OPENWRT_DIR}"

echo "=== 1. 更新 feeds ==="
./scripts/feeds update -a

echo "=== 2. 应用 openwrt-common 公共 feeds 补丁 ==="
bash "${COMMON_DIR}/scripts/patch-common-feeds.sh" "${OPENWRT_DIR}"

echo "=== 3. 为 qemu-ga.init 注入 virtio-serial 通道保护（防物理机/无通道 VM 每 5s 刷屏） ==="
QEMU_GA_INIT="${OPENWRT_DIR}/feeds/packages/utils/qemu/files/qemu-ga.init"
if [ ! -f "${QEMU_GA_INIT}" ]; then
  echo "ERROR: 未找到 qemu-ga.init: ${QEMU_GA_INIT}" >&2
  exit 1
fi
if ! grep -q 'org\.qemu\.guest_agent\.0' "${QEMU_GA_INIT}"; then
  python3 -B - "${QEMU_GA_INIT}" <<'PY'
from pathlib import Path
import sys

p = Path(sys.argv[1])
txt = p.read_text(encoding="utf-8")
anchor = "start_service() {\n"
guard = 'start_service() {\n\t[ -e /dev/virtio-ports/org.qemu.guest_agent.0 ] || return 0\n'
if anchor not in txt:
    raise SystemExit(f"ERROR: {p} 未命中 start_service() 锚点")
p.write_text(txt.replace(anchor, guard, 1), encoding="utf-8")
PY
  echo "✓ qemu-ga.init 已注入 virtio-serial 通道存在保护"
fi

echo "=== 4. 安装 feeds（应用补丁后生成干净包索引） ==="
./scripts/feeds install -a
echo "✓ x86-64 feeds 补丁与安装全部完成"
