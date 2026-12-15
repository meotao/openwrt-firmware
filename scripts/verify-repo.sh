#!/usr/bin/env bash
# [INPUT]: 扫描 25.12-x86-64 分支 configs/、scripts/、files/、.github/workflows/、CLAUDE.md 及关联的 openwrt-common
# [OUTPUT]: 联动执行 openwrt-common 门禁 + 本分支语法、YAML、FlowCone 锁版、零 TurboACC 纯净度、上游锚点烟雾与 GEB 同构校验
# [POS]: 25.12-x86-64 分支的本地与 CI 统一门禁入口
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

# shellcheck source=scripts/common-lib.sh
source "${SCRIPT_DIR}/common-lib.sh"
COMMON_DIR="$(resolve_common_dir "${REPO_ROOT}")"

echo "=== [0/6] 联动校验公共组件仓 (openwrt-common) ==="
bash "${COMMON_DIR}/scripts/verify-common.sh"

echo "=== [1/6] Shell 与 Python 静态语法检查 ==="
for sh_file in scripts/*.sh scripts/versions.env; do
  bash -n "${sh_file}"
done
for posix_file in files/etc/uci-defaults/*; do
  sh -n "${posix_file}"
done
python3 -B -c 'import ast, sys; [ast.parse(open(p, encoding="utf-8").read(), p) for p in sys.argv[1:]]' scripts/smoke-test-qemu.py
echo "✓ 语法检查通过"

echo "=== [2/6] GitHub Actions YAML 与自动 Release 门禁检查 ==="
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
    "enable_opensurge:",
    "ads_rule_preset:",
    "upnp_policy:",
    "integrate-flowcone.sh",
    "x86_64-unknown-linux-musl",
    "qemu-system-x86",
    "smoke-test-qemu.py",
    "inputs.publish_release != false",
    "softprops/action-gh-release",
    "fail_on_unmatched_files: true",
):
    assert required in build_wf, f"build-firmware.yml 缺少必要配置: {required}"
assert "integrate-turboacc.sh" not in build_wf, "x86-64 分支不得调用 integrate-turboacc.sh"
print("✓ workflow 门禁校验通过")
PY

echo "=== [3/6] 锁版门禁（COMMON_REF + ImmortalWrt + FlowCone） ==="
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

echo "=== [4/6] x86-64 FlowCone / 软流表 / BBR / 零 TurboACC 纯净度校验 ==="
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
if grep -rnE 'CONFIG_PACKAGE_(luci-app-turboacc|kmod-shortcut-fe).*(=y)' configs/; then
  echo "ERROR: x86-64 分支不得启用 TurboACC / SFE" >&2
  exit 1
fi
for accel_rule in \
  "flow_offloading='1'" \
  "flow_offloading_hw='0'" \
  "fullcone='0'" \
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
grep -qF 'org.qemu.guest_agent.0' scripts/patch-feeds.sh || {
  echo "ERROR: scripts/patch-feeds.sh 缺少 qemu-ga virtio-serial 通道保护" >&2
  exit 1
}
echo "✓ x86-64 FlowCone / 软卸载 / BBR / qemu-ga 保护校验通过"

echo "=== [5/6] 上游源码锚点、FlowCone 锁版与 x86-64 Vermagic 烟雾校验 ==="
if [ "${VERIFY_UPSTREAM:-1}" = "1" ]; then
  IMMORTALWRT_REPO="${IMMORTALWRT_REPO}" \
  IMMORTALWRT_BRANCH="${IMMORTALWRT_BRANCH}" \
  IMMORTALWRT_COMMIT="${IMMORTALWRT_COMMIT}" \
  FLOWCONE_REPO="${FLOWCONE_REPO}" \
  FLOWCONE_VERSION="${FLOWCONE_VERSION}" \
  FLOWCONE_COMMIT="${FLOWCONE_COMMIT}" \
  VERMAGIC_X86_64="${VERMAGIC_X86_64}" \
  python3 -B - <<'PY'
import concurrent.futures
import os
import re
import urllib.request

def raw_base(repo_url: str, commit: str) -> str:
    slug = repo_url.rstrip("/").removesuffix(".git").split("github.com/", 1)[1]
    return f"https://raw.githubusercontent.com/{slug}/{commit}"

def fetch_text(url: str, timeout: int = 20) -> str:
    req = urllib.request.Request(url, headers={"User-Agent": "openwrt-firmware-verify/1.0"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        if resp.status != 200:
            raise RuntimeError(f"HTTP {resp.status}: {url}")
        return resp.read().decode("utf-8")

def check_head(url: str, timeout: int = 20) -> None:
    req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": "openwrt-firmware-verify/1.0"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        if resp.status != 200:
            raise RuntimeError(f"HTTP {resp.status}: {url}")

owrt_base = raw_base(os.environ["IMMORTALWRT_REPO"], os.environ["IMMORTALWRT_COMMIT"])
fc_base = raw_base(os.environ["FLOWCONE_REPO"], os.environ["FLOWCONE_COMMIT"])
fc_ver = os.environ["FLOWCONE_VERSION"]
rel_ver = os.environ["IMMORTALWRT_BRANCH"].lstrip("v")
vermagic = os.environ["VERMAGIC_X86_64"]

head_urls = [
    f"{owrt_base}/target/linux/x86/Makefile",
    f"{owrt_base}/package/network/config/firewall4/Makefile",
    f"{fc_base}/openwrt/flowcone/Makefile",
    f"{fc_base}/openwrt/nat6/Makefile",
    f"{fc_base}/openwrt/luci-app-flowcone/Makefile",
    f"{fc_base}/Cargo.lock",
    f"{fc_base}/crates/flowcone-daemon/Cargo.toml",
    f"{fc_base}/crates/flowcone-daemon/ebpf/flowcone-ebpf.bin",
]

with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
    f_kdef = ex.submit(fetch_text, f"{owrt_base}/include/kernel-defaults.mk")
    f_cargo = ex.submit(fetch_text, f"{fc_base}/Cargo.toml")
    f_qga = ex.submit(fetch_text, "https://raw.githubusercontent.com/immortalwrt/packages/openwrt-25.12/utils/qemu/files/qemu-ga.init")
    head_futs = [ex.submit(check_head, u) for u in head_urls]
    kdef_text = f_kdef.result()
    cargo_text = f_cargo.result()
    qga_text = f_qga.result()
    for f in head_futs:
        f.result()

# 1. kernel-defaults.mk vermagic 与 qemu-ga.init 补丁锚点
assert re.search(r"MKHASH.*md5.*\.vermagic", kdef_text), \
    "include/kernel-defaults.mk 缺少 MKHASH md5 .vermagic 锚点"
assert "start_service() {\n" in qga_text, \
    "immortalwrt/packages qemu-ga.init 缺少 start_service() 锚点"

# 2. FlowCone Cargo.toml 版本号与 FLOWCONE_VERSION 一致
m_ver = re.search(r'^version\s*=\s*"([^"]+)"', cargo_text, re.M)
assert m_ver and m_ver.group(1) == fc_ver, \
    f"FlowCone Cargo.toml 版本 ({m_ver.group(1) if m_ver else 'MISSING'}) 与 FLOWCONE_VERSION ({fc_ver}) 不一致"

# 3. 官方 x86-64 Vermagic 一致性校验
kmods_urls = [
    f"https://downloads.immortalwrt.org/releases/{rel_ver}/targets/x86/64/kmods/",
    f"https://mirrors.nju.edu.cn/immortalwrt/releases/{rel_ver}/targets/x86/64/kmods/",
]
kmods_html = None
last_err = None
for u in kmods_urls:
    try:
        kmods_html = fetch_text(u, timeout=15)
        break
    except Exception as e:
        last_err = e
if kmods_html is None:
    raise SystemExit(f"ERROR: 无法拉取官方 x86-64 kmods 索引: {last_err}")
assert vermagic in kmods_html, \
    f"VERMAGIC_X86_64 ({vermagic}) 与官方 {rel_ver} kmods 目录不匹配"

print(f"✓ 上游烟雾校验通过 (ImmortalWrt {rel_ver} / FlowCone {fc_ver} / ebpf-bin OK / vermagic={vermagic[:8]})")
PY
else
  echo "⚠ VERIFY_UPSTREAM=0，已跳过上游在线锚点烟雾校验"
fi

echo "=== [6/6] GEB 分形文档同构门禁（L1 / L2 / L3） ==="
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
    *sorted((root / "scripts").glob("*.py")),
    root / "scripts/versions.env",
    *sorted((root / "files/etc/uci-defaults").glob("*")),
]
for f in l3_files:
    head = "\n".join(f.read_text(encoding="utf-8").splitlines()[:10])
    for tag in ("[INPUT]:", "[OUTPUT]:", "[POS]:", "[PROTOCOL]:"):
        assert tag in head, f"L3 文件头缺少 {tag}: {f}"

print(f"✓ 25.12-x86-64 GEB 同构门禁通过（校验 {len(l2_dirs)} 份 L2、{len(l3_files)} 份 L3）")
PY
