#!/usr/bin/env bash
# [INPUT]: 参数为 <openwrt_dir> [prebuild|postbuild]（默认 postbuild）；依赖 scripts/{versions.env,common-lib.sh,abi_gate.py}、configs/kernel/ 三份官方静态基线、官方 kernel-debug.tar.zst（SHA-256 锁定），以及构建树的 git、pahole、zstd
# [OUTPUT]: prebuild 执行门禁 2；postbuild 执行门禁 2～6（零内核补丁源码树、自然 vermagic、内核 .config、同版 pahole 双边全类型布局、Module.symvers），任一失败即非零退出
# [POS]: scripts/ 的 x86-64 内核 ABI 门禁入口，由 assemble-config.sh（编译前）与 build-firmware.yml（编译后、收集产物前）调用
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/versions.env
source "${SCRIPT_DIR}/versions.env"
# shellcheck source=scripts/common-lib.sh
source "${SCRIPT_DIR}/common-lib.sh"

OPENWRT_DIR="$(cd "${1:?Usage: verify-kernel-abi.sh <openwrt_dir> [prebuild|postbuild]}" && pwd)"
STAGE="${2:-postbuild}"
case "${STAGE}" in
  prebuild | postbuild) ;;
  *)
    echo "ERROR: 阶段仅支持 prebuild 或 postbuild，收到: ${STAGE}" >&2
    exit 1
    ;;
esac

BASELINE="${REPO_ROOT}/configs/kernel/official-25.12.2-x86-64"
ABI_GATE="${SCRIPT_DIR}/abi_gate.py"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

die() {
  echo "ERROR: $*" >&2
  exit 1
}

only_one() {
  local label="$1"
  shift
  if [ "$#" -ne 1 ] || [ ! -e "$1" ]; then
    die "${label} 必须恰好存在一个，实际: $*"
  fi
  printf '%s\n' "$1"
}

unpack_zst() {
  local zstd_bin="${OPENWRT_DIR}/staging_dir/host/bin/zstd"
  [ -x "${zstd_bin}" ] || zstd_bin="$(command -v zstd)" || die "缺少 zstd，无法解压基线"
  [ -s "$1" ] || die "基线缺失: $1"
  "${zstd_bin}" -q -d -c "$1" > "$2"
}

gate2_source_tree() {
  assert_pristine_x86_kernel "${OPENWRT_DIR}" "${IMMORTALWRT_COMMIT}" "${KERNEL_PATCHVER}"
  [ -s "${OPENWRT_DIR}/.config" ] || die "缺少 ${OPENWRT_DIR}/.config"
  if grep -E '^CONFIG_PACKAGE_(luci-app-turboacc|kmod-shortcut-fe|kmod-shortcut-fe-cm|kmod-fast-classifier)=[ym]$' "${OPENWRT_DIR}/.config"; then
    die "x86-64 必须保持零内核补丁（禁用 TurboACC/SFE）"
  fi
  [ ! -e "${OPENWRT_DIR}/package/turboacc" ] || die "源码树不应存在 package/turboacc"
  echo "✓ target/linux/{generic,x86} 与锁定 commit 一致，零内核补丁"
}

gate3_vermagic() {
  local natural recomputed
  [ ! -e "${OPENWRT_DIR}/vermagic" ] || die "源码树存在强制覆盖用的 vermagic 文件"
  # shellcheck disable=SC2016
  grep -qF "grep '=[ym]' \$(LINUX_DIR)/.config.set | LC_ALL=C sort | \$(MKHASH) md5 > \$(LINUX_DIR)/.vermagic" \
    "${OPENWRT_DIR}/include/kernel-defaults.mk" || die "kernel-defaults.mk 的 vermagic 生成规则被改动"
  [ -s "${LINUX_DIR}/.vermagic" ] || die "缺少 ${LINUX_DIR}/.vermagic"
  [ -s "${LINUX_DIR}/.config.set" ] || die "缺少 ${LINUX_DIR}/.config.set"
  natural="$(tr -d '[:space:]' < "${LINUX_DIR}/.vermagic")"
  recomputed="$(config_set_vermagic "${LINUX_DIR}/.config.set")"
  if [ "${natural}" != "${VERMAGIC_X86_64}" ] || [ "${recomputed}" != "${natural}" ]; then
    diff <(grep '=[ym]' "${BASELINE}.config.set" | LC_ALL=C sort) \
      <(grep '=[ym]' "${LINUX_DIR}/.config.set" | LC_ALL=C sort) | head -40 >&2 || true
    die "自然 vermagic 不匹配: 构建 ${natural}，复算 ${recomputed}，官方 ${VERMAGIC_X86_64}"
  fi
  echo "✓ 自然生成的 vermagic 等于官方值 ${natural}"
}

gate4_kernel_config() {
  python3 -B "${ABI_GATE}" config "${BASELINE}.config" "${LINUX_DIR}/.config"
}

gate5_type_layout() {
  local pahole="${OPENWRT_DIR}/staging_dir/host/bin/pahole" version
  local zstd_bin="${OPENWRT_DIR}/staging_dir/host/bin/zstd"
  local dbg_tar="${WORK}/kernel-debug.tar.zst" got_sha
  local rel name our_file off_file i
  local rels=(
    vmlinux
    net/netfilter/nf_conntrack.ko
    net/netfilter/nf_tables.ko
    net/netfilter/nf_conntrack_netlink.ko
    net/netfilter/nf_flow_table.ko
    net/netfilter/nf_nat.ko
    net/ipv4/netfilter/nf_socket_ipv4.ko
    net/netfilter/nft_ct.ko
    net/netfilter/nft_socket.ko
  )
  [ -x "${pahole}" ] || die "缺少构建树自带的 ${pahole}（CONFIG_DWARVES 未生效）"
  [ -x "${zstd_bin}" ] || zstd_bin="$(command -v zstd)" || die "缺少 zstd"
  version="$("${pahole}" --version)"
  echo "  pahole 版本: ${version}（同版双边比对官方 kernel-debug 与本次产物）"

  curl -fsSL --retry 3 --connect-timeout 20 -o "${dbg_tar}" "${KERNEL_DEBUG_URL}" \
    || die "下载官方 x86-64 kernel-debug 失败: ${KERNEL_DEBUG_URL}"
  got_sha="$(sha256sum "${dbg_tar}" | awk '{print $1}')"
  [ "${got_sha}" = "${KERNEL_DEBUG_SHA256}" ] \
    || die "官方 kernel-debug SHA-256 校验失败: ${got_sha} != ${KERNEL_DEBUG_SHA256}"

  mkdir -p "${WORK}/off" "${WORK}/off-dump" "${WORK}/our-dump"
  "${zstd_bin}" -q -d -c "${dbg_tar}" | tar -xf - -C "${WORK}/off" --wildcards \
    '*/vmlinux' 'vmlinux' \
    '*/nf_conntrack.ko' '*/nf_tables.ko' '*/nf_conntrack_netlink.ko' \
    '*/nf_flow_table.ko' '*/nf_nat.ko' '*/nf_socket_ipv4.ko' \
    '*/nft_ct.ko' '*/nft_socket.ko' 2>/dev/null || true

  local pids=() names=() off_args=() our_args=()
  for rel in "${rels[@]}"; do
    name="$(basename "${rel}" .ko)"
    our_file="${LINUX_DIR}/${rel}"
    [ -s "${our_file}" ] || die "缺少本次构建的调试内核对象: ${our_file}"
    off_file="$(find "${WORK}/off" -type f -name "$(basename "${rel}")" | head -n 2)"
    [ "$(printf '%s\n' "${off_file}" | grep -c .)" -eq 1 ] \
      || die "官方 kernel-debug 中未找到唯一的 $(basename "${rel}"): ${off_file}"
    "${pahole}" -F dwarf "${off_file}" > "${WORK}/off-dump/${name}.txt" &
    pids+=("$!")
    names+=("off/${name}")
    "${pahole}" -F dwarf "${our_file}" > "${WORK}/our-dump/${name}.txt" &
    pids+=("$!")
    names+=("our/${name}")
    off_args+=("${name}=${WORK}/off-dump/${name}.txt")
    our_args+=("${name}=${WORK}/our-dump/${name}.txt")
  done
  for i in "${!pids[@]}"; do
    wait "${pids[$i]}" || die "pahole 导出失败: ${names[$i]}"
  done

  python3 -B "${ABI_GATE}" pack \
    --pahole-version "${version}" \
    --note "source: ${KERNEL_DEBUG_URL}" \
    --note "sha256: ${KERNEL_DEBUG_SHA256}" \
    --output "${WORK}/official.pahole" \
    "${off_args[@]}"
  python3 -B "${ABI_GATE}" types \
    --pahole-version "${version}" \
    --baseline "${WORK}/official.pahole" \
    "${our_args[@]}"
}

gate6_symvers() {
  unpack_zst "${BASELINE}.symvers.zst" "${WORK}/official.symvers"
  python3 -B "${ABI_GATE}" symvers "${WORK}/official.symvers" "${LINUX_DIR}/Module.symvers"
}

FAILED=()
run_gate() {
  local label="$1" rc
  shift
  echo "=== ${label} ==="
  set +e
  (
    set -e
    "$@"
  )
  rc=$?
  set -e
  if [ "${rc}" -ne 0 ]; then
    echo "✗ ${label} 失败（退出码 ${rc}）" >&2
    FAILED+=("${label}")
  fi
}

run_gate "门禁 2：内核源码树" gate2_source_tree
if [ "${STAGE}" = "postbuild" ]; then
  LINUX_DIR="$(only_one "内核构建目录" "${OPENWRT_DIR}"/build_dir/target-*/linux-x86_64/linux-"${KERNEL_PATCHVER}".*/)"
  LINUX_DIR="${LINUX_DIR%/}"
  run_gate "门禁 3：自然 vermagic" gate3_vermagic
  run_gate "门禁 4：内核 .config" gate4_kernel_config
  run_gate "门禁 5：pahole 全类型布局" gate5_type_layout
  run_gate "门禁 6：Module.symvers" gate6_symvers
fi

if [ "${#FAILED[@]}" -ne 0 ]; then
  printf 'ERROR: 内核 ABI 门禁未通过，禁止收集或发布产物:\n' >&2
  printf '  - %s\n' "${FAILED[@]}" >&2
  exit 1
fi
echo "✓ x86-64 内核 ABI 门禁（${STAGE}）全部通过"
