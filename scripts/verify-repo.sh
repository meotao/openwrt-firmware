#!/usr/bin/env bash
# [INPUT]: 扫描 25.12-x86-64 分支 configs/、scripts/、files/、.github/workflows/、CLAUDE.md 及关联的 openwrt-common；可选参数 --skip-common
# [OUTPUT]: 联动执行 openwrt-common 门禁 + 本分支语法、YAML、Fork PR 隔离、FlowCone 锁版、门禁 1（官方 x86-64 内核 ABI 基线自证）、零 TurboACC 纯净度、ABI 离线自测、上游锚点烟雾与 GEB 同构校验
# [POS]: 25.12-x86-64 分支的本地与 CI 统一门禁入口
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

# shellcheck source=scripts/common-lib.sh
source "${SCRIPT_DIR}/common-lib.sh"

SKIP_COMMON=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --skip-common)
      SKIP_COMMON=1
      shift
      ;;
    *)
      echo "ERROR: 不支持的参数: $1" >&2
      exit 1
      ;;
  esac
done

COMMON_DIR=""
if [ "${SKIP_COMMON}" -eq 0 ]; then
  COMMON_DIR="$(resolve_common_dir "${REPO_ROOT}")"
  echo "=== [0/6] 联动校验公共组件仓 (openwrt-common) ==="
  bash "${COMMON_DIR}/scripts/verify-common.sh"
else
  echo "=== [0/6] --skip-common：Fork PR 无私钥上下文，跳过公共仓联动校验 ==="
fi

echo "=== [1/6] Shell 与 Python 静态语法检查 ==="
for sh_file in scripts/*.sh scripts/versions.env; do
  bash -n "${sh_file}"
done
for posix_file in files/etc/uci-defaults/*; do
  sh -n "${posix_file}"
done
python3 -B -c 'import ast, sys; [ast.parse(open(p, encoding="utf-8").read(), p) for p in sys.argv[1:]]' \
  scripts/smoke-test-qemu.py \
  scripts/abi_gate.py
echo "✓ 语法检查通过"

echo "=== [2/6] GitHub Actions YAML、Fork PR 隔离与 ABI 门禁步骤检查 ==="
COMMON_DIR="${COMMON_DIR}" python3 - <<'PY'
import os
from pathlib import Path

try:
    import yaml
except ImportError:
    yaml = None

for wf in Path(".github/workflows").glob("*.yml"):
    text = wf.read_text(encoding="utf-8")
    assert "\t" not in text, f"{wf}: 禁止使用 Tab 缩进"
    assert "jobs:" in text and "on:" in text, f"{wf}: 缺少必要顶层字段"
    if yaml is not None:
        data = yaml.safe_load(text)
        assert isinstance(data, dict) and "jobs" in data, f"{wf}: 无效 workflow 结构"

build_wf = Path(".github/workflows/build-firmware.yml").read_text(encoding="utf-8")
verify_block = build_wf.split("\n  verify:\n")[1].split("\n  build:\n")[0]
build_block = build_wf.split("\n  build:\n")[1]

for required in (
    "repository: meotao/openwrt-common",
    "secrets.COMMON_DEPLOY_KEY",
    "secrets.OPENFLOW_DEPLOY_KEY",
    "bash scripts/verify-repo.sh --skip-common",
    "enable_openflow:",
    "upnp_policy:",
    "default: 'default_safe'",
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
assert "persist-credentials: false" in verify_block, "verify checkout 必须配置 persist-credentials: false"
assert "source scripts/versions.env" not in verify_block, "verify 阶段不得直接 source 未审 PR 的 versions.env"
assert "-size -1024c" not in build_wf, "禁止对 dl/ 按 <1024c 误删合法小文件"
assert "enable_opensurge" not in build_wf and "OPENSURGE_" not in build_wf and "ads_rule_preset" not in build_wf, \
    "build-firmware.yml 不得残留已废弃的 OpenSurge 构建选项、广告预设开关或密钥"
assert 'realpath "$WORKSPACE/openwrt/package/openflow-suite"' in build_block, \
    "go_meta 必须通过 realpath $WORKSPACE/openwrt/package/openflow-suite 定位 OpenFlow sources.json"

abi_step = """      - name: 内核 ABI 门禁
        run: bash scripts/verify-kernel-abi.sh "$WORKSPACE/openwrt" postbuild

      - name: 收集并校验固件产物
"""
assert build_wf.count("      - name: 内核 ABI 门禁\n") == 1 and abi_step in build_wf, \
    "“内核 ABI 门禁”步骤缺失、被加条件，或不在“收集并校验固件产物”之前"
assert build_wf.index("      - name: 编译固件\n") < build_wf.index(abi_step), \
    "“内核 ABI 门禁”必须在“编译固件”之后"
assert "continue-on-error" not in build_wf, "构建流程不得忽略失败"
print("✓ workflow、Fork PR 隔离与 ABI 门禁步骤校验通过")
PY

echo "=== [3/6] 锁版门禁（COMMON_REF + ImmortalWrt + FlowCone）与门禁 1（官方 x86-64 ABI 基线自证） ==="
# shellcheck source=scripts/versions.env
source scripts/versions.env
for var in COMMON_REF IMMORTALWRT_COMMIT FLOWCONE_COMMIT; do
  val="${!var:-}"
  if ! [[ "${val}" =~ ^[0-9a-f]{40}$ ]]; then
    echo "ERROR: ${var} 必须为 40 位完整 Git Commit SHA，当前值: ${val}" >&2
    exit 1
  fi
done
if ! [[ "${KERNEL_DEBUG_SHA256:-}" =~ ^[0-9a-f]{64}$ ]]; then
  echo "ERROR: KERNEL_DEBUG_SHA256 必须为 64 位 SHA-256，当前值: ${KERNEL_DEBUG_SHA256:-}" >&2
  exit 1
fi
KERNEL_BASE="configs/kernel/official-25.12.2-x86-64"
set_md5="$(config_set_vermagic "${KERNEL_BASE}.config.set")"
if [ "${set_md5}" != "${VERMAGIC_X86_64}" ]; then
  echo "ERROR: 官方 config.set 的 md5 ${set_md5} 不等于 vermagic ${VERMAGIC_X86_64}" >&2
  exit 1
fi
command -v zstd >/dev/null 2>&1 || { echo "ERROR: 缺少 zstd，无法校验内核 ABI 基线" >&2; exit 1; }
python3 -B - <<'PY'
import hashlib
from pathlib import Path

d = Path("configs/kernel")
names = {f"official-25.12.2-x86-64.{ext}" for ext in ("config", "config.set", "symvers.zst")}
listed = {}
for line in (d / "sha256sums").read_text(encoding="utf-8").splitlines():
    digest, name = line.split("  ", 1)
    listed[name] = digest
assert set(listed) == names, f"configs/kernel/sha256sums 清单异常: {sorted(listed)}"
assert {p.name for p in d.iterdir()} == names | {"sha256sums"}, "configs/kernel/ 存在未登记或缺失的文件"
for name, digest in listed.items():
    assert hashlib.sha256((d / name).read_bytes()).hexdigest() == digest, f"内核 ABI 基线损坏: {name}"
PY
if grep -nE '> *vermagic|TOPDIR\)/vermagic|MKHASH' scripts/apply-defaults.sh; then
  echo "ERROR: scripts/apply-defaults.sh 重新引入了 vermagic 强制覆盖" >&2
  exit 1
fi
echo "✓ 锁版门禁与门禁 1 通过（vermagic=${VERMAGIC_X86_64}，三份静态基线校验通过，无强制覆盖）"

echo "=== [4/6] x86-64 FlowCone / 软流表 / BBR / 零 TurboACC 纯净度与 ABI 离线自测 ==="
for sym in \
  'CONFIG_TARGET_x86_64_DEVICE_generic=y' \
  'CONFIG_PACKAGE_flowcone=y' \
  'CONFIG_PACKAGE_nat6=y' \
  'CONFIG_PACKAGE_luci-app-flowcone=y' \
  'CONFIG_PACKAGE_luci-i18n-flowcone-zh-cn=y' \
  'CONFIG_PACKAGE_kmod-sched-core=y' \
  'CONFIG_PACKAGE_kmod-sched-bpf=y' \
  'CONFIG_KERNEL_BPF_EVENTS=y' \
  'CONFIG_KERNEL_BPF_STREAM_PARSER=y' \
  'CONFIG_KERNEL_DEBUG_INFO_BTF=y' \
  'CONFIG_KERNEL_DEBUG_INFO_BTF_MODULES=y' \
  '# CONFIG_KERNEL_DEBUG_INFO_REDUCED is not set' \
  'CONFIG_KERNEL_FTRACE=y' \
  'CONFIG_KERNEL_KPROBES=y' \
  'CONFIG_KERNEL_KPROBE_EVENTS=y' \
  'CONFIG_KERNEL_MODULE_ALLOW_BTF_MISMATCH=y' \
  'CONFIG_KERNEL_NETKIT=y' \
  'CONFIG_KERNEL_PERF_EVENTS=y' \
  'CONFIG_KERNEL_XDP_SOCKETS=y'; do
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
python3 -B - <<'PY'
import subprocess
import tempfile
from pathlib import Path

with tempfile.TemporaryDirectory() as tmp:
    t = Path(tmp)
    base_cfg = Path("configs/kernel/official-25.12.2-x86-64.config")
    subprocess.run(["python3", "-B", "scripts/abi_gate.py", "config", str(base_cfg), str(base_cfg)], check=True)
    bad_cfg = t / "bad.config"
    bad_cfg.write_text(base_cfg.read_text(encoding="utf-8") + "\nCONFIG_NF_CONNTRACK_CHAIN_EVENTS=y\n", encoding="utf-8")
    rc = subprocess.run(["python3", "-B", "scripts/abi_gate.py", "config", str(base_cfg), str(bad_cfg)], capture_output=True)
    assert rc.returncode != 0, "abi_gate.py config 未拦截新增 CONFIG_NF_CONNTRACK_CHAIN_EVENTS=y"

    sym = t / "official.symvers"
    subprocess.run(["zstd", "-q", "-d", "-c", "configs/kernel/official-25.12.2-x86-64.symvers.zst"], stdout=sym.open("wb"), check=True)
    subprocess.run(["python3", "-B", "scripts/abi_gate.py", "symvers", str(sym), str(sym)], check=True)
    bad_sym = t / "bad.symvers"
    bad_sym.write_text("\n".join(sym.read_text(encoding="utf-8").splitlines()[1:]) + "\n", encoding="utf-8")
    rc = subprocess.run(["python3", "-B", "scripts/abi_gate.py", "symvers", str(sym), str(bad_sym)], capture_output=True)
    assert rc.returncode != 0, "abi_gate.py symvers 未拦截符号缺失"
print("✓ x86-64 FlowCone / 软卸载 / BBR / qemu-ga 保护与 ABI 离线正反向自测通过")
PY

echo "=== [5/6] 上游源码锚点、FlowCone 锁版与 x86-64 Vermagic 烟雾校验 ==="
if [ "${VERIFY_UPSTREAM:-1}" = "1" ]; then
  IMMORTALWRT_REPO="${IMMORTALWRT_REPO}" \
  IMMORTALWRT_BRANCH="${IMMORTALWRT_BRANCH}" \
  IMMORTALWRT_COMMIT="${IMMORTALWRT_COMMIT}" \
  FLOWCONE_REPO="${FLOWCONE_REPO}" \
  FLOWCONE_VERSION="${FLOWCONE_VERSION}" \
  FLOWCONE_COMMIT="${FLOWCONE_COMMIT}" \
  VERMAGIC_X86_64="${VERMAGIC_X86_64}" \
  KERNEL_DEBUG_SHA256="${KERNEL_DEBUG_SHA256}" \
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
    f_sha = ex.submit(fetch_text, f"https://downloads.immortalwrt.org/releases/{rel_ver}/targets/x86/64/sha256sums")
    head_futs = [ex.submit(check_head, u) for u in head_urls]
    kdef_text = f_kdef.result()
    cargo_text = f_cargo.result()
    qga_text = f_qga.result()
    sha_text = f_sha.result()
    for f in head_futs:
        f.result()

assert kdef_text.count("\t$(SCRIPT_DIR)/package-metadata.pl kconfig $(TMP_DIR)/.packageinfo") == 1, \
    "include/kernel-defaults.mk 缺少唯一 package-metadata.pl kconfig 锚点"
assert "start_service() {\n" in qga_text, \
    "immortalwrt/packages qemu-ga.init 缺少 start_service() 锚点"
assert f"{os.environ['KERNEL_DEBUG_SHA256']} *kernel-debug.tar.zst" in sha_text, \
    "KERNEL_DEBUG_SHA256 与官方 sha256sums 不匹配"

m_ver = re.search(r'^version\s*=\s*"([^"]+)"', cargo_text, re.M)
assert m_ver and m_ver.group(1) == fc_ver, \
    f"FlowCone Cargo.toml 版本 ({m_ver.group(1) if m_ver else 'MISSING'}) 与 FLOWCONE_VERSION ({fc_ver}) 不一致"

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
