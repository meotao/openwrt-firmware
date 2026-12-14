#!/usr/bin/env bash
# [INPUT]: 扫描 25.12-x86-64 分支 configs/、scripts/、files/、.github/workflows/、CLAUDE.md 及关联的 openwrt-common
# [OUTPUT]: 联动执行 openwrt-common 门禁 + 本分支语法、YAML、FlowCone 锁版、零 TurboACC 纯净度、BBR/软卸载配置与 GEB 同构校验
# [POS]: 25.12-x86-64 分支的本地与 CI 统一门禁入口
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

# shellcheck source=scripts/common-lib.sh
source "${SCRIPT_DIR}/common-lib.sh"
COMMON_DIR="$(resolve_common_dir "${REPO_ROOT}")"

echo "=== [0/5] 联动校验公共组件仓 (openwrt-common) ==="
bash "${COMMON_DIR}/scripts/verify-common.sh"

echo "=== [1/5] Shell 静态语法检查 ==="
for sh_file in scripts/*.sh scripts/versions.env; do
  bash -n "${sh_file}"
done
for posix_file in files/etc/uci-defaults/*; do
  sh -n "${posix_file}"
done
echo "✓ 语法检查通过"

echo "=== [2/5] GitHub Actions YAML 与自动 Release 门禁检查 ==="
python3 - <<'PY'
from pathlib import Path

try:
    import yaml
except ImportError:
    for wf in Path(".github/workflows").glob("*.yml"):
        text = wf.read_text(encoding="utf-8")
        assert "\t" not in text, f"{wf}: 禁止使用 Tab 缩进"
        assert "jobs:" in text and "on:" in text, f"{wf}: 缺少必要顶层字段"
else:
    for wf in Path(".github/workflows").glob("*.yml"):
        data = yaml.safe_load(wf.read_text(encoding="utf-8"))
        assert isinstance(data, dict) and "jobs" in data, f"{wf}: 无效 workflow 结构"

build_wf = Path(".github/workflows/build-firmware.yml").read_text(encoding="utf-8")
for required in (
    "repository: meotao/openwrt-common",
    "secrets.COMMON_DEPLOY_KEY",
    "integrate-flowcone.sh",
    "x86_64-unknown-linux-musl",
    "inputs.publish_release != false",
    "softprops/action-gh-release",
    "fail_on_unmatched_files: true",
):
    assert required in build_wf, f"build-firmware.yml 缺少必要配置: {required}"
assert "integrate-turboacc.sh" not in build_wf, "x86-64 分支不得调用 integrate-turboacc.sh"
print("✓ workflow 门禁校验通过")
PY

echo "=== [3/5] 锁版门禁（COMMON_REF + ImmortalWrt + FlowCone） ==="
# shellcheck source=scripts/versions.env
source scripts/versions.env
for var in COMMON_REF IMMORTALWRT_COMMIT FLOWCONE_COMMIT; do
  val="${!var:-}"
  if ! [[ "${val}" =~ ^[0-9a-f]{40}$ ]]; then
    echo "ERROR: ${var} 必须为 40 位完整 Git Commit SHA，当前值: ${val}" >&2
    exit 1
  fi
done
echo "✓ 锁版门禁通过"

echo "=== [4/5] x86-64 FlowCone / 软流表 / BBR / 零 TurboACC 纯净度校验 ==="
for sym in \
  'CONFIG_TARGET_x86_64_DEVICE_generic=y' \
  'CONFIG_PACKAGE_flowcone=y' \
  'CONFIG_PACKAGE_nat6=y' \
  'CONFIG_PACKAGE_luci-app-flowcone=y' \
  'CONFIG_PACKAGE_luci-i18n-flowcone-zh-cn=y' \
  'CONFIG_PACKAGE_kmod-sched-core=y' \
  'CONFIG_PACKAGE_kmod-sched-bpf=y'; do
  grep -q "^${sym}$" configs/device.config || {
    echo "ERROR: configs/device.config 缺少 ${sym}" >&2
    exit 1
  }
done
if grep -rnE 'CONFIG_PACKAGE_(luci-app-turboacc|kmod-nft-fullcone|kmod-shortcut-fe).*(=y)' configs/; then
  echo "ERROR: x86-64 分支不得启用 TurboACC / nft-fullcone / SFE" >&2
  exit 1
fi
for accel_rule in \
  "flow_offloading='1'" \
  "flow_offloading_hw='0'" \
  "nat6='0'" \
  "enable_v4='1'" \
  "enable_v6='0'"; do
  grep -qF "${accel_rule}" files/etc/uci-defaults/94-accel-defaults || {
    echo "ERROR: 94-accel-defaults 缺少 ${accel_rule}" >&2
    exit 1
  }
done
grep -q '^net\.ipv4\.tcp_congestion_control=bbr$' files/etc/sysctl.d/99-x86-bbr.conf || {
  echo "ERROR: files/etc/sysctl.d/99-x86-bbr.conf 缺少 BBR 配置" >&2
  exit 1
}
echo "✓ x86-64 FlowCone / 软卸载 / BBR 校验通过"

echo "=== [5/5] GEB 分形文档同构门禁（L1 / L2 / L3） ==="
python3 - <<'PY'
from pathlib import Path

root = Path(".")
assert (root / "CLAUDE.md").is_file(), "缺少根目录 L1 CLAUDE.md"
l1_text = (root / "CLAUDE.md").read_text(encoding="utf-8")
for top_dir in (".github", "configs", "files", "scripts"):
    assert f"{top_dir}/" in l1_text, f"根目录 CLAUDE.md 未收录模块 {top_dir}/"
    assert (root / top_dir / "CLAUDE.md").is_file(), f"缺少 L2 文档: {top_dir}/CLAUDE.md"

l2_dirs = [root / ".github", root / "configs", root / "files", root / "scripts"]
for d in l2_dirs:
    l2_text = (d / "CLAUDE.md").read_text(encoding="utf-8")
    for child in sorted(d.iterdir()):
        if child.name in ("CLAUDE.md", "__pycache__") or child.name.startswith("."):
            continue
        marker = f"{child.name}/" if child.is_dir() else child.name
        assert marker in l2_text, f"{d}/CLAUDE.md 未登记成员: {marker}"

l3_files = [
    *sorted((root / "scripts").glob("*.sh")),
    root / "scripts/versions.env",
    *sorted((root / "files/etc/uci-defaults").glob("*")),
]
for f in l3_files:
    head = "\n".join(f.read_text(encoding="utf-8").splitlines()[:10])
    for tag in ("[INPUT]:", "[OUTPUT]:", "[POS]:", "[PROTOCOL]:"):
        assert tag in head, f"L3 文件头缺少 {tag}: {f}"

print(f"✓ 25.12-x86-64 GEB 同构门禁通过（校验 {len(l2_dirs)} 份 L2、{len(l3_files)} 份 L3）")
PY
