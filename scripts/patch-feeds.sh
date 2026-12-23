#!/usr/bin/env bash
# [INPUT]: 依赖 scripts/common-lib.sh、openwrt-common/scripts/patch-common-feeds.sh、scripts/patch-firewall-turboacc-ssot.py 与 scripts/patch-rax3000m-emmc.py；参数为 <openwrt_dir>
# [OUTPUT]: 更新 feeds、应用公共 feeds 补丁、将 luci-app-firewall 收口为 Turbo ACC 单一真相源只读展示、注入 cmcc_rax3000m-emmc (.bin) 机型后执行 feeds install
# [POS]: 25.12-rax3000m-emmc 分支的 feeds 更新与机型修补入口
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

echo "=== 2b. 将 luci-app-firewall 收口为 Turbo ACC 单一真相源（只读展示） ==="
python3 "${SCRIPT_DIR}/patch-firewall-turboacc-ssot.py" "${OPENWRT_DIR}/feeds/luci/applications/luci-app-firewall"

echo "=== 3. 注入 CMCC RAX3000M eMMC (hanwckf/Kwrt 7 分区 .bin) 机型 ==="
python3 "${SCRIPT_DIR}/patch-rax3000m-emmc.py" "${OPENWRT_DIR}"

echo "=== 4. 安装 feeds（应用补丁后生成干净包索引） ==="
./scripts/feeds install -a
echo "✓ RAX3000M eMMC feeds 补丁与安装全部完成"
