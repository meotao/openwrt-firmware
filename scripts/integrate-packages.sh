#!/usr/bin/env bash
# [INPUT]: 依赖 scripts/versions.env、scripts/patch-maofan.py 与环境变量 OPENSURGE_LOCAL_DIR / OPENSURGE_DEPLOY_KEY / OPENSURGE_REPO_TOKEN；参数为 <openwrt_dir>
# [OUTPUT]: 向 <openwrt_dir>/package 集成并修补 MaoFan 4 包，接入 OpenSurge 符号链接并预置默认分流保护配置（支持 tag/branch/SHA）
# [POS]: scripts/ 的第三方与自研包集成器，在 feeds update 之前执行
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/versions.env
source "${SCRIPT_DIR}/versions.env"

OPENWRT_DIR="$(cd "${1:?Usage: integrate-packages.sh <openwrt_dir>}" && pwd)"
WORKSPACE_PARENT="$(dirname "${OPENWRT_DIR}")"

TMP_WORK="$(mktemp -d)"
trap 'rm -rf "${TMP_WORK}"' EXIT

clone_ref() {
  local repo_url="$1"
  local ref="$2"
  local dest="$3"
  shift 3
  mkdir -p "${dest}"
  git -C "${dest}" init --quiet
  git -C "${dest}" "$@" fetch --quiet --depth=1 "${repo_url}" "${ref}"
  git -C "${dest}" checkout --quiet --detach FETCH_HEAD
}

echo "=== 1. 整合 MaoFan 主题与仪表盘 (${MAOFAN_TAG}) ==="
MAOFAN_CLONE="${TMP_WORK}/luci-theme-maofan"
git clone --depth=1 --branch "${MAOFAN_TAG}" "${MAOFAN_REPO}.git" "${MAOFAN_CLONE}"

rm -rf "${OPENWRT_DIR}/package/maofan"
mkdir -p "${OPENWRT_DIR}/package/maofan"
for pkg in luci-theme-maofan luci-app-maofan maofan-data maofan-stun; do
  if [ ! -f "${MAOFAN_CLONE}/packages/${pkg}/Makefile" ]; then
    echo "ERROR: MaoFan 缺少预期包目录: packages/${pkg}" >&2
    exit 1
  fi
  cp -a "${MAOFAN_CLONE}/packages/${pkg}" "${OPENWRT_DIR}/package/maofan/${pkg}"
done
python3 "${SCRIPT_DIR}/patch-maofan.py" "${OPENWRT_DIR}/package/maofan"
echo "✓ MaoFan 4 包就位并完成权限/性能修补 (luci-theme-maofan / luci-app-maofan / maofan-data / maofan-stun)"

echo "=== 2. 整合自研 OpenSurge (${OPENSURGE_REF}) ==="
OPENSURGE_STAGE="${WORKSPACE_PARENT}/opensurge-router"
rm -rf "${OPENSURGE_STAGE}" "${OPENWRT_DIR}/package/opensurge"

if [ -n "${OPENSURGE_LOCAL_DIR:-}" ]; then
  if [ ! -f "${OPENSURGE_LOCAL_DIR}/package/opensurge/Makefile" ]; then
    echo "ERROR: OPENSURGE_LOCAL_DIR 无效: ${OPENSURGE_LOCAL_DIR}" >&2
    exit 1
  fi
  cp -a "${OPENSURGE_LOCAL_DIR}" "${OPENSURGE_STAGE}"
  echo ">>> 使用本地 OpenSurge 源码目录: ${OPENSURGE_LOCAL_DIR}"
elif [ -n "${OPENSURGE_DEPLOY_KEY:-}" ]; then
  KEY_FILE="${TMP_WORK}/opensurge_deploy_key"
  KNOWN_HOSTS="${TMP_WORK}/known_hosts"
  printf '%s\n' "${OPENSURGE_DEPLOY_KEY}" > "${KEY_FILE}"
  chmod 0600 "${KEY_FILE}"
  OPENSURGE_SSH_URL="git@github.com:${OPENSURGE_REPO#https://github.com/}.git"
  echo ">>> 使用单仓只读 Deploy Key 拉取 ${OPENSURGE_SSH_URL} (${OPENSURGE_REF})"
  GIT_SSH_COMMAND="ssh -i ${KEY_FILE} -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=${KNOWN_HOSTS}" \
    clone_ref "${OPENSURGE_SSH_URL}" "${OPENSURGE_REF}" "${OPENSURGE_STAGE}"
else
  GIT_AUTH_ARGS=()
  if [ -n "${OPENSURGE_REPO_TOKEN:-}" ]; then
    AUTH_B64="$(printf 'x-access-token:%s' "${OPENSURGE_REPO_TOKEN}" | base64 | tr -d '\n')"
    GIT_AUTH_ARGS=(-c "http.https://github.com/.extraheader=AUTHORIZATION: basic ${AUTH_B64}")
  fi
  if ! clone_ref "${OPENSURGE_REPO}.git" "${OPENSURGE_REF}" "${OPENSURGE_STAGE}" "${GIT_AUTH_ARGS[@]}"; then
    echo "ERROR: 拉取 ${OPENSURGE_REPO} (${OPENSURGE_REF}) 失败。请配置 OPENSURGE_DEPLOY_KEY / OPENSURGE_REPO_TOKEN 或临时公开源仓。" >&2
    exit 1
  fi
fi

test -f "${OPENSURGE_STAGE}/package/opensurge/Makefile"
test -f "${OPENSURGE_STAGE}/inputs/sources.json"

# 预置 OpenSurge 默认分流保护（核心异常断线保护开、屏蔽海外 QUIC 开、国内流量内核直通开、Apple 隐藏 IP 关、WebRTC/STUN 关）
OPENSURGE_NET_JSON="${OPENSURGE_STAGE}/package/opensurge/files/etc/opensurge/network.json"
test -f "${OPENSURGE_NET_JSON}"
python3 - "${OPENSURGE_NET_JSON}" <<'PY'
import json
import sys
from pathlib import Path

p = Path(sys.argv[1])
data = json.loads(p.read_text(encoding="utf-8"))
data["disable_udp_quic"] = True
data["china_ip_bypass"] = True
data.pop("block_apple_private_relay", None)
guard = data.get("destination_guard")
if not isinstance(guard, dict):
    guard = {}
guard["enabled"] = True
guard["fail_closed"] = True
guard["webrtc_mode"] = "off"
data["destination_guard"] = guard
p.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

# 强断言校验
check = json.loads(p.read_text(encoding="utf-8"))
assert check.get("disable_udp_quic") is True
assert check.get("china_ip_bypass") is True
assert not check.get("block_apple_private_relay")
dg = check.get("destination_guard") or {}
assert dg.get("enabled") is True and dg.get("fail_closed") is True and dg.get("webrtc_mode") == "off"
PY
echo "✓ OpenSurge 默认分流保护已预置 (fail_closed=on / quic=on / china_bypass=on / apple_relay=off / webrtc=off)"

# 预拉取 OpenSurge 锁定的上游仓库 (opensurge + mihomo)，避免并行 make 阶段网络抖动
python3 "${OPENSURGE_STAGE}/upstream/baseline.py" fetch

# 通过符号链接暴露给 OpenWrt，保持 package/opensurge/Makefile 内 realpath 指向仓库根
ln -s "${OPENSURGE_STAGE}/package/opensurge" "${OPENWRT_DIR}/package/opensurge"
echo "✓ OpenSurge 已链接至 package/opensurge -> ${OPENSURGE_STAGE}/package/opensurge"
