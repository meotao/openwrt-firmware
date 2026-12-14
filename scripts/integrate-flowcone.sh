#!/usr/bin/env bash
# [INPUT]: 依赖 scripts/versions.env 中的 FLOWCONE_REPO 与 FLOWCONE_COMMIT；参数为 <openwrt_dir>
# [OUTPUT]: 锁定检出 FlowCone，向 <openwrt_dir>/package/flowcone 注入 flowcone/nat6/luci-app-flowcone 与内联 Rust/eBPF 源码树，并预拉取 Cargo 依赖
# [POS]: 25.12-x86-64 分支的零内核补丁 Full-Cone NAT 集成器，替代 TurboACC
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/versions.env
source "${SCRIPT_DIR}/versions.env"

OPENWRT_DIR="$(cd "${1:?Usage: integrate-flowcone.sh <openwrt_dir>}" && pwd)"

TMP_WORK="$(mktemp -d)"
trap 'rm -rf "${TMP_WORK}"' EXIT

echo "============================================"
echo "  整合锁定版 FlowCone (${FLOWCONE_VERSION})"
echo "  FLOWCONE_COMMIT: ${FLOWCONE_COMMIT}"
echo "============================================"

FLOWCONE_CLONE="${TMP_WORK}/FlowCone"
mkdir -p "${FLOWCONE_CLONE}"
git -C "${FLOWCONE_CLONE}" init --quiet
git -C "${FLOWCONE_CLONE}" fetch --quiet --depth=1 "${FLOWCONE_REPO}.git" "${FLOWCONE_COMMIT}"
git -C "${FLOWCONE_CLONE}" checkout --quiet --detach FETCH_HEAD

# 校验上游包目录与预编译 eBPF 对象完整性
for pkg in flowcone nat6 luci-app-flowcone; do
  test -f "${FLOWCONE_CLONE}/openwrt/${pkg}/Makefile" || {
    echo "ERROR: FlowCone 缺少预期包目录: openwrt/${pkg}" >&2
    exit 1
  }
done
test -f "${FLOWCONE_CLONE}/crates/flowcone-daemon/ebpf/flowcone-ebpf.bin" || {
  echo "ERROR: FlowCone 缺少预编译 eBPF 对象 crates/flowcone-daemon/ebpf/flowcone-ebpf.bin" >&2
  exit 1
}

DEST="${OPENWRT_DIR}/package/flowcone"
rm -rf "${DEST}"
mkdir -p "${DEST}"
for pkg in flowcone nat6 luci-app-flowcone; do
  cp -a "${FLOWCONE_CLONE}/openwrt/${pkg}" "${DEST}/${pkg}"
done

# 将 Rust 工作区与预编译 eBPF 直接放入 package/flowcone/flowcone/，使 Makefile 自动命中本地源码树、杜绝构建期浮动 clone master
cp -a "${FLOWCONE_CLONE}/Cargo.toml" "${DEST}/flowcone/"
cp -a "${FLOWCONE_CLONE}/Cargo.lock" "${DEST}/flowcone/"
cp -a "${FLOWCONE_CLONE}/crates" "${DEST}/flowcone/"
cp -a "${FLOWCONE_CLONE}/LICENSE" "${DEST}/flowcone/"

# 若宿主机已有 cargo，预拉取锁定的 crates 依赖，避免并行 make 阶段网络抖动
if command -v cargo >/dev/null 2>&1; then
  echo ">>> 预拉取 FlowCone Cargo 锁定依赖..."
  cargo fetch --locked --manifest-path "${DEST}/flowcone/Cargo.toml"
fi

test -f "${DEST}/flowcone/crates/flowcone-daemon/Cargo.toml"
test -f "${DEST}/flowcone/crates/flowcone-daemon/ebpf/flowcone-ebpf.bin"
echo "✓ FlowCone ${FLOWCONE_VERSION} (${FLOWCONE_COMMIT:0:12}) 已就位（零内核补丁 / 原生 fw4 兼容）"
