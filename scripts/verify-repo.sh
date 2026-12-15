#!/usr/bin/env bash
# [INPUT]: 扫描 25.12-rax3000m-emmc 分支 configs/、scripts/、files/、.github/workflows/、CLAUDE.md 及关联的 openwrt-common
# [OUTPUT]: 联动执行 openwrt-common 门禁 + 本分支语法、YAML、锁版、RAX3000M eMMC 配置、上游锚点烟雾演练与 GEB 同构校验
# [POS]: 25.12-rax3000m-emmc 分支的本地与 CI 统一门禁入口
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
python3 -B -c 'import ast, sys; [ast.parse(open(p, encoding="utf-8").read(), p) for p in sys.argv[1:]]' scripts/patch-rax3000m-emmc.py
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
    "inputs.publish_release != false",
    "softprops/action-gh-release",
    "fail_on_unmatched_files: true",
):
    assert required in build_wf, f"build-firmware.yml 缺少必要配置: {required}"
print("✓ workflow 门禁校验通过")
PY

echo "=== [3/6] 锁版门禁（COMMON_REF + TurboACC） ==="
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
echo "✓ 锁版门禁通过"

echo "=== [4/6] RAX3000M eMMC 设备配置、注入补丁与加速态校验 ==="
for sym in \
  'CONFIG_TARGET_mediatek_filogic_DEVICE_cmcc_rax3000m-emmc=y' \
  'CONFIG_PACKAGE_kmod-mt7915e=y' \
  'CONFIG_PACKAGE_wpad-openssl=y' \
  'CONFIG_PACKAGE_luci-app-turboacc=y' \
  'CONFIG_PACKAGE_kmod-nft-fullcone=y'; do
  grep -q "^${sym}$" configs/device.config || {
    echo "ERROR: configs/device.config 缺少 ${sym}" >&2
    exit 1
  }
done
grep -qF 'patch-rax3000m-emmc.py' scripts/patch-feeds.sh || {
  echo "ERROR: scripts/patch-feeds.sh 缺少 patch-rax3000m-emmc.py 调用" >&2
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
echo "✓ RAX3000M eMMC 配置与加速态校验通过"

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
]

with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
    futs = {p: ex.submit(fetch_text, f"{owrt_base}/{p}") for p in owrt_files}
    futs["add_turboacc.sh"] = ex.submit(fetch_text, f"{turbo_luci_base}/add_turboacc.sh")
    fetched = {k: f.result() for k, f in futs.items()}

# 1. 双轮幂等演练 patch-rax3000m-emmc.py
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

# 2. kernel-defaults.mk vermagic 补丁锚点
assert re.search(r"MKHASH.*md5.*\.vermagic", fetched["include/kernel-defaults.mk"]), \
    "include/kernel-defaults.mk 缺少 MKHASH md5 .vermagic 锚点"

# 3. TurboACC add_turboacc.sh 锚点 + firewall4/nftables/libnftnl 精确匹配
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

# 4. 官方 Filogic Vermagic 一致性校验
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

print(f"✓ 25.12-rax3000m-emmc GEB 同构门禁通过（校验 {len(l2_dirs)} 份 L2、{len(l3_files)} 份 L3）")
PY
