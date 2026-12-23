#!/usr/bin/env bash
# [INPUT]: 扫描 25.12-rax3000m-emmc 分支 configs/、patches/、scripts/、files/、.github/workflows/、CLAUDE.md 及关联的 openwrt-common；可选参数 --skip-common
# [OUTPUT]: 联动执行 openwrt-common 门禁 + 本分支语法、YAML、锁版、门禁 1（官方内核 ABI 基线自证）、RAX3000M eMMC 配置、TurboACC 单一真相源修补、ABI 门禁脚本正反向自测、上游锚点烟雾演练与 GEB 同构校验
# [POS]: 25.12-rax3000m-emmc 分支的本地与 CI 统一门禁入口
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
  scripts/patch-rax3000m-emmc.py \
  scripts/patch-firewall-turboacc-ssot.py \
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
    "inputs.publish_release != false",
    "softprops/action-gh-release",
    "fail_on_unmatched_files: true",
):
    assert required in build_wf, f"build-firmware.yml 缺少必要配置: {required}"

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
assert "sfe" not in build_wf.lower(), "SFE 会破坏官方 kmod ABI，workflow 不得保留 SFE 选项或文案"

common_dir = os.environ.get("COMMON_DIR", "").strip()
if common_dir:
    common_int = Path(common_dir) / "scripts/integrate-common-packages.sh"
    assert common_int.is_file(), f"缺少 {common_int}"
    c_text = common_int.read_text(encoding="utf-8")
    assert ".openflow-stage" in c_text and ".openwrt-common-stage" in c_text, \
        "common 集成脚本必须使用带标记的独立 .openflow-stage 暂存目录"
print("✓ workflow、Fork PR 隔离与 ABI 门禁步骤校验通过")
PY

echo "=== [3/6] 锁版门禁（COMMON_REF + TurboACC）与门禁 1（官方内核 ABI 基线自证） ==="
# shellcheck source=scripts/versions.env
source scripts/versions.env
for var in COMMON_REF IMMORTALWRT_COMMIT TURBOACC_LUCI_COMMIT TURBOACC_PACKAGE_COMMIT; do
  val="${!var:-}"
  if ! [[ "${val}" =~ ^[0-9a-f]{40}$ ]]; then
    echo "ERROR: ${var} 必须为 40 位完整 Git Commit SHA，当前值: ${val}" >&2
    exit 1
  fi
done
if grep -rn --exclude=verify-repo.sh 'raw.githubusercontent.com/chenmozhijin/turboacc/luci/' scripts/ .github/workflows/; then
  echo "ERROR: 禁止使用浮动 luci 分支拉取 add_turboacc.sh" >&2
  exit 1
fi
KERNEL_BASE="configs/kernel/official-25.12.2-filogic"
set_md5="$(config_set_vermagic "${KERNEL_BASE}.config.set")"
if [ "${set_md5}" != "${VERMAGIC_MEDIATEK_FILOGIC}" ]; then
  echo "ERROR: 官方 config.set 的 md5 ${set_md5} 不等于 vermagic ${VERMAGIC_MEDIATEK_FILOGIC}" >&2
  exit 1
fi
command -v zstd >/dev/null 2>&1 || { echo "ERROR: 缺少 zstd，无法校验内核 ABI 基线" >&2; exit 1; }
python3 -B - <<'PY'
import hashlib
from pathlib import Path

d = Path("configs/kernel")
names = {f"official-25.12.2-filogic.{ext}" for ext in ("config", "config.set", "pahole.zst", "symvers.zst")}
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
if grep -rnE --exclude=verify-repo.sh 'cp +\$\(TOPDIR\)/vermagic|CHAIN_EVENTS=y' scripts/ .github/workflows/; then
  echo "ERROR: 重新引入了 vermagic 强制覆盖或 CHAIN_EVENTS 内核改动" >&2
  exit 1
fi
[ ! -e configs/sfe.config ] || { echo "ERROR: 已停用的 configs/sfe.config 不应存在" >&2; exit 1; }
test -s patches/fullconenat-nft/020-never-claim-ct-notifier-slot.patch
echo "✓ 锁版门禁与门禁 1 通过（vermagic=${VERMAGIC_MEDIATEK_FILOGIC}，四份基线校验通过，无强制覆盖）"

echo "=== [4/6] RAX3000M eMMC 设备配置、注入补丁、加速态与 ABI 离线自测 ==="
for sym in \
  'CONFIG_TARGET_mediatek_filogic_DEVICE_cmcc_rax3000m-emmc=y' \
  'CONFIG_PACKAGE_kmod-mt7915e=y' \
  'CONFIG_PACKAGE_wpad-openssl=y' \
  'CONFIG_PACKAGE_luci-app-turboacc=y' \
  'CONFIG_PACKAGE_kmod-nft-fullcone=y' \
  'CONFIG_KERNEL_ARM_PMU=y' \
  'CONFIG_KERNEL_ARM_PMUV3=y' \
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
grep -qF 'patch-rax3000m-emmc.py' scripts/patch-feeds.sh || {
  echo "ERROR: scripts/patch-feeds.sh 缺少 patch-rax3000m-emmc.py 调用" >&2
  exit 1
}
grep -qF 'patch-firewall-turboacc-ssot.py' scripts/patch-feeds.sh || {
  echo "ERROR: scripts/patch-feeds.sh 缺少 patch-firewall-turboacc-ssot.py 调用" >&2
  exit 1
}
grep -qF '*cmcc_rax3000m-emmc*sysupgrade*.bin' scripts/collect-artifacts.sh || {
  echo "ERROR: scripts/collect-artifacts.sh 缺少 cmcc_rax3000m-emmc sysupgrade.bin 校验" >&2
  exit 1
}
for accel_rule in \
  "sw_flow='1'" \
  "hw_flow='0'" \
  "sfe_flow='0'" \
  "bbr_cca='1'" \
  "fullcone_nat='1'"; do
  grep -qF "${accel_rule}" files/etc/uci-defaults/94-accel-defaults || {
    echo "ERROR: 94-accel-defaults 缺少 ${accel_rule}" >&2
    exit 1
  }
done
grep -qF 'msgstr "Turbo ACC"' scripts/integrate-turboacc.sh || {
  echo "ERROR: scripts/integrate-turboacc.sh 缺少 Turbo ACC 改名补丁" >&2
  exit 1
}
[ "${DEFAULT_LAN_IP:-}" = "192.168.100.1" ] || {
  echo "ERROR: scripts/versions.env DEFAULT_LAN_IP 必须为 192.168.100.1，当前: ${DEFAULT_LAN_IP:-}" >&2
  exit 1
}
grep -qF 'DEFAULT_LAN_IP="${DEFAULT_LAN_IP}"' scripts/apply-defaults.sh || {
  echo "ERROR: scripts/apply-defaults.sh 未透传 DEFAULT_LAN_IP 到 apply-common-defaults.sh" >&2
  exit 1
}

# 离线自测：SFE 拒绝 + abi_gate.py 使用真实官方基线正反向校验
if bash scripts/integrate-turboacc.sh /tmp true >/dev/null 2>&1; then
  echo "ERROR: integrate-turboacc.sh 未拦截 ENABLE_SFE=true" >&2
  exit 1
fi
python3 -B - <<'PY'
import importlib.util, subprocess, sys, tempfile
from pathlib import Path

spec = importlib.util.spec_from_file_location("fw_ssot", Path("scripts/patch-firewall-turboacc-ssot.py"))
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

with tempfile.TemporaryDirectory() as tmp:
    t = Path(tmp)
    # 1. patch-firewall-turboacc-ssot.py 幂等自测
    fw_dir = t / "luci-app-firewall"
    zjs = fw_dir / "htdocs/luci-static/resources/view/firewall/zones.js"
    zjs.parent.mkdir(parents=True)
    zjs.write_text("function f() {\n" + mod.OLD_FULLCONE_BLOCK + "\n" + mod.OLD_OFFLOAD_BLOCK + "\n}\n", encoding="utf-8")
    for _ in (1, 2):
        subprocess.run([sys.executable, "scripts/patch-firewall-turboacc-ssot.py", str(fw_dir)], check=True)
    out = zjs.read_text(encoding="utf-8")
    assert mod.NEW_FULLCONE_BLOCK in out and mod.NEW_OFFLOAD_BLOCK in out
    assert out.count("o.readonly = true;") == 3
    assert "opensurge" not in out.lower(), "防火墙页公开文案不得出现内部组件名 OpenSurge"

    # 2. abi_gate.py 真实官方基线正反向自测
    base_cfg = Path("configs/kernel/official-25.12.2-filogic.config")
    subprocess.run(["python3", "-B", "scripts/abi_gate.py", "config", str(base_cfg), str(base_cfg)], check=True)
    bad_cfg = t / "bad.config"
    bad_cfg.write_text(base_cfg.read_text(encoding="utf-8") + "\nCONFIG_NF_CONNTRACK_CHAIN_EVENTS=y\n", encoding="utf-8")
    rc = subprocess.run(["python3", "-B", "scripts/abi_gate.py", "config", str(base_cfg), str(bad_cfg)], capture_output=True)
    assert rc.returncode != 0, "abi_gate.py config 未拦截新增 CONFIG_NF_CONNTRACK_CHAIN_EVENTS=y"

    sym = t / "official.symvers"
    subprocess.run(["zstd", "-q", "-d", "-c", "configs/kernel/official-25.12.2-filogic.symvers.zst"], stdout=sym.open("wb"), check=True)
    subprocess.run(["python3", "-B", "scripts/abi_gate.py", "symvers", str(sym), str(sym)], check=True)
    bad_sym = t / "bad.symvers"
    bad_sym.write_text("\n".join(sym.read_text(encoding="utf-8").splitlines()[1:]) + "\n", encoding="utf-8")
    rc = subprocess.run(["python3", "-B", "scripts/abi_gate.py", "symvers", str(sym), str(bad_sym)], capture_output=True)
    assert rc.returncode != 0, "abi_gate.py symvers 未拦截符号缺失"
print("✓ RAX3000M eMMC 配置、TurboACC 单一真相源与 ABI 离线正反向自测通过")
PY

echo "=== [5/6] 上游源码锚点、TurboACC 锁版与 Filogic Vermagic 烟雾校验 ==="
if [ "${VERIFY_UPSTREAM:-1}" = "1" ]; then
  IMMORTALWRT_REPO="${IMMORTALWRT_REPO}" \
  IMMORTALWRT_BRANCH="${IMMORTALWRT_BRANCH}" \
  IMMORTALWRT_COMMIT="${IMMORTALWRT_COMMIT}" \
  TURBOACC_REPO="${TURBOACC_REPO}" \
  TURBOACC_LUCI_COMMIT="${TURBOACC_LUCI_COMMIT}" \
  TURBOACC_PACKAGE_COMMIT="${TURBOACC_PACKAGE_COMMIT}" \
  VERMAGIC_MEDIATEK_FILOGIC="${VERMAGIC_MEDIATEK_FILOGIC}" \
  python3 -B - <<'PY'
import concurrent.futures
import os
import re
import subprocess
import tempfile
import urllib.request
from pathlib import Path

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
turbo_luci_base = raw_base(os.environ["TURBOACC_REPO"], os.environ["TURBOACC_LUCI_COMMIT"])
turbo_pkg_base = raw_base(os.environ["TURBOACC_REPO"], os.environ["TURBOACC_PACKAGE_COMMIT"])
rel_ver = os.environ["IMMORTALWRT_BRANCH"].lstrip("v")
vermagic = os.environ["VERMAGIC_MEDIATEK_FILOGIC"]

owrt_files = [
    "target/linux/mediatek/dts/mt7981b-cmcc-rax3000m.dts",
    "target/linux/mediatek/image/filogic.mk",
    "target/linux/mediatek/filogic/base-files/etc/board.d/02_network",
    "target/linux/mediatek/filogic/base-files/etc/hotplug.d/firmware/11-mt76-caldata",
    "target/linux/mediatek/filogic/base-files/lib/upgrade/platform.sh",
    "include/kernel-defaults.mk",
    "package/network/config/firewall4/Makefile",
    "package/network/utils/nftables/Makefile",
    "package/libs/libnftnl/Makefile",
    "package/network/utils/fullconenat-nft/Makefile",
]

with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
    futs = {p: ex.submit(fetch_text, f"{owrt_base}/{p}") for p in owrt_files}
    futs["add_turboacc.sh"] = ex.submit(fetch_text, f"{turbo_luci_base}/add_turboacc.sh")
    fetched = {k: f.result() for k, f in futs.items()}

with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    for rel in owrt_files[:5]:
        dst = root / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_text(fetched[rel], encoding="utf-8")
    for round_no in (1, 2):
        res = subprocess.run(
            ["python3", "-B", "scripts/patch-rax3000m-emmc.py", str(root)],
            capture_output=True, text=True, check=False,
        )
        if res.returncode != 0:
            raise SystemExit(f"ERROR: patch-rax3000m-emmc.py 第 {round_no} 轮演练失败:\n{res.stdout}\n{res.stderr}")
    plat = (root / "target/linux/mediatek/filogic/base-files/lib/upgrade/platform.sh").read_text(encoding="utf-8")
    hits = plat.count("cmcc,rax3000m-emmc|\\")
    assert hits == 2, f"platform.sh 应精确注入 2 处 cmcc,rax3000m-emmc，实际: {hits}"

assert fetched["include/kernel-defaults.mk"].count("\t$(SCRIPT_DIR)/package-metadata.pl kconfig $(TMP_DIR)/.packageinfo") == 1, \
    "include/kernel-defaults.mk 缺少唯一 package-metadata.pl kconfig 锚点"
assert "\nPKG_RELEASE:=3\n" in fetched["package/network/utils/fullconenat-nft/Makefile"], \
    "官方 fullconenat-nft PKG_RELEASE 不是预期 3"

assert re.search(r"^git clone .*turboacc/turboacc", fetched["add_turboacc.sh"], re.M), \
    "TurboACC add_turboacc.sh 缺少 git clone 锚点"
fw4_ver = re.search(r"^PKG_SOURCE_VERSION:=(\S+)", fetched["package/network/config/firewall4/Makefile"], re.M).group(1)
nft_ver = re.search(r"^PKG_VERSION:=(\S+)", fetched["package/network/utils/nftables/Makefile"], re.M).group(1)
libnftnl_ver = re.search(r"^PKG_VERSION:=(\S+)", fetched["package/libs/libnftnl/Makefile"], re.M).group(1)

turbo_targets = [
    f"{turbo_pkg_base}/firewall4-{fw4_ver}/firewall4/Makefile",
    f"{turbo_pkg_base}/nftables-{nft_ver}/nftables/Makefile",
    f"{turbo_pkg_base}/libnftnl-{libnftnl_ver}/libnftnl/Makefile",
]
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
    for f in [ex.submit(check_head, u) for u in turbo_targets]:
        f.result()

kmods_urls = [
    f"https://downloads.immortalwrt.org/releases/{rel_ver}/targets/mediatek/filogic/kmods/",
    f"https://mirrors.nju.edu.cn/immortalwrt/releases/{rel_ver}/targets/mediatek/filogic/kmods/",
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
    raise SystemExit(f"ERROR: 无法拉取官方 Filogic kmods 索引: {last_err}")
assert vermagic in kmods_html, \
    f"VERMAGIC_MEDIATEK_FILOGIC ({vermagic}) 与官方 {rel_ver} kmods 目录不匹配"

print(f"✓ 上游烟雾校验通过 (ImmortalWrt {rel_ver} / fw4={fw4_ver[:8]} / nft={nft_ver} / libnftnl={libnftnl_ver} / vermagic={vermagic[:8]})")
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
for top_dir in (".github", "configs", "files", "patches", "scripts"):
    assert f"{top_dir}/" in l1_text, f"根目录 CLAUDE.md 未收录模块 {top_dir}/"
    assert (root / top_dir / "CLAUDE.md").is_file(), f"缺少 L2 文档: {top_dir}/CLAUDE.md"

l2_dirs = [root / ".github", root / "configs", root / "files", root / "patches", root / "scripts"]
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

print(f"✓ 25.12-rax3000m-emmc GEB 同构门禁通过（校验 {len(l2_dirs)} 份 L2、{len(l3_files)} 份 L3）")
PY
