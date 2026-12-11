#!/usr/bin/env bash
# [INPUT]: 扫描仓库 configs/、scripts/、files/、.github/workflows/ 与各层 CLAUDE.md
# [OUTPUT]: 执行语法、禁包、TurboACC 锁版、Vermagic 隔离与 GEB 分形同构校验，失败即非零退出
# [POS]: scripts/ 的本地与 CI 统一门禁入口，将工程规范沉淀为可执行校验
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

echo "=== [1/6] Shell 与 Python 静态语法检查 ==="
for sh_file in scripts/*.sh scripts/versions.env; do
  bash -n "${sh_file}"
done
for posix_file in files/etc/uci-defaults/* files/etc/hotplug.d/iface/* files/usr/sbin/*; do
  sh -n "${posix_file}"
done
python3 -m py_compile scripts/patch-ttyd-menu.py
echo "✓ 语法检查通过"

echo "=== [2/6] GitHub Actions YAML 与自动 Release 门禁检查 ==="
python3 - <<'PY'
from pathlib import Path
import sys

try:
    import yaml
except ImportError:
    print("⚠ 未安装 PyYAML，执行基础缩进与键位检查")
    for wf in Path(".github/workflows").glob("*.yml"):
        text = wf.read_text(encoding="utf-8")
        assert "\t" not in text, f"{wf}: 禁止使用 Tab 缩进"
        assert "jobs:" in text and "on:" in text, f"{wf}: 缺少必要顶层字段"
else:
    for wf in Path(".github/workflows").glob("*.yml"):
        data = yaml.safe_load(wf.read_text(encoding="utf-8"))
        assert isinstance(data, dict) and "jobs" in data, f"{wf}: 无效 workflow 结构"

build_wf = Path(".github/workflows/build-firmware.yml").read_text(encoding="utf-8")
for bad in (
    "github.event.inputs.publish_release == true",
    "github.event.inputs.enable_ssh == true",
):
    assert bad not in build_wf, f"build-firmware.yml 禁止字符串与布尔值比较陷阱: {bad}"
for required in (
    "inputs.publish_release != false",
    "softprops/action-gh-release",
    "fail_on_unmatched_files: true",
):
    assert required in build_wf, f"build-firmware.yml 缺少自动发布 Release 必要配置: {required}"
print("✓ workflow 与自动 Release 门禁校验通过")
PY

echo "=== [3/6] 已删除包残留门禁（quickstart / adguardhome / argon / istore） ==="
if grep -rnE 'CONFIG_PACKAGE_(quickstart|luci-app-quickstart|luci-i18n-quickstart|luci-app-adguardhome|adguardhome|luci-theme-argon|luci-app-argon-config|luci-app-store).*(=y)' configs/; then
  echo "ERROR: configs/ 中残留已删除包启用项" >&2
  exit 1
fi
if grep -rnE 'luci-theme-argon|luci-app-argon-config|luci-app-adguardhome|luci-app-quickstart|luci-app-store|nas-packages|linkease/istore' scripts/ .github/workflows/ files/ | grep -vE 'verify-repo\.sh|assemble-config\.sh'; then
  echo "ERROR: 脚本或工作流中残留已删除包引用" >&2
  exit 1
fi
echo "✓ 禁包门禁通过"

echo "=== [4/6] TurboACC 锁版门禁 ==="
# shellcheck source=scripts/versions.env
source scripts/versions.env
for var in TURBOACC_LUCI_COMMIT TURBOACC_PACKAGE_COMMIT; do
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
echo "✓ TurboACC 锁版门禁通过"

echo "=== [5/6] 平台 Vermagic 隔离与必选包配置检查 ==="
if [ "${VERMAGIC_MEDIATEK_FILOGIC}" = "${VERMAGIC_X86_64}" ]; then
  echo "ERROR: filogic 与 x86_64 不得共用相同 vermagic" >&2
  exit 1
fi
for sym in \
  CONFIG_PACKAGE_opensurge=y \
  CONFIG_PACKAGE_luci-app-openclash=y \
  CONFIG_PACKAGE_luci-app-package-manager=y \
  CONFIG_PACKAGE_luci-theme-maofan=y \
  CONFIG_PACKAGE_luci-app-maofan=y \
  CONFIG_PACKAGE_maofan-data=y \
  CONFIG_PACKAGE_maofan-stun=y \
  CONFIG_PACKAGE_kmod-nft-tproxy=y \
  CONFIG_PACKAGE_kmod-nf-conntrack-netlink=y \
  CONFIG_PACKAGE_dnsmasq-full=y; do
  grep -q "^${sym}$" configs/common/base.config || {
    echo "ERROR: configs/common/base.config 缺少 ${sym}" >&2
    exit 1
  }
done
grep -q '^CONFIG_PACKAGE_bmgsw=y$' configs/devices/seed-ac2.config || {
  echo "ERROR: configs/devices/seed-ac2.config 缺少 CONFIG_PACKAGE_bmgsw=y" >&2
  exit 1
}
for ipv6_rule in \
  "filter_aaaa='0'" \
  "ip6ifaceid='eui64'" \
  "ra='server'" \
  "dhcpv6='disabled'" \
  "ndp='disabled'" \
  "dns_service='0'"; do
  grep -qF "${ipv6_rule}" files/etc/uci-defaults/92-ipv6-defaults || {
    echo "ERROR: 92-ipv6-defaults 缺少默认 IPv6 关键项: ${ipv6_rule}" >&2
    exit 1
  }
done
mirror_count="$(grep -c '^https://' files/etc/pkg-mirrors.list || true)"
if [ "${mirror_count}" -lt 5 ]; then
  echo "ERROR: files/etc/pkg-mirrors.list 有效镜像数量不足 (${mirror_count})" >&2
  exit 1
fi
grep -q '^https://downloads\.immortalwrt\.org$' files/etc/pkg-mirrors.list || {
  echo "ERROR: files/etc/pkg-mirrors.list 缺少官方源兜底" >&2
  exit 1
}
echo "✓ Vermagic、必选包、默认 IPv6 与双模软件源镜像池检查通过"

echo "=== [6/6] GEB 分形文档同构门禁（L1 / L2 / L3） ==="
python3 - <<'PY'
from pathlib import Path
import sys

root = Path(".")
marker = "[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md"

# 1. L1 必须存在
assert (root / "CLAUDE.md").is_file(), "缺少 L1 /CLAUDE.md"

# 2. L2 覆盖所有代码/配置目录且无幽灵条目
l2_dirs = [
    Path(".github"),
    Path("configs"),
    Path("configs/common"),
    Path("configs/platforms"),
    Path("configs/devices"),
    Path("files"),
    Path("scripts"),
]
for d in l2_dirs:
    doc = d / "CLAUDE.md"
    assert doc.is_file(), f"缺少 L2 {doc}"
    text = doc.read_text(encoding="utf-8")
    assert marker in text or "变更时更新此头部，然后检查 CLAUDE.md" in text, f"{doc} 缺少协议标记"
    for child in sorted(d.iterdir()):
        if child.name in ("CLAUDE.md", ".DS_Store", "__pycache__"):
            continue
        expected = child.name + ("/" if child.is_dir() else "")
        assert expected in text, f"L2 {doc} 漏列成员: {expected}"

# 3. 所有脚本与运行期文件携带 L3 四段标记
l3_files = (
    list((root / "scripts").glob("*.sh"))
    + list((root / "scripts").glob("*.py"))
    + [root / "scripts/versions.env"]
    + list((root / "files/etc/uci-defaults").iterdir())
    + list((root / "files/etc/hotplug.d/iface").iterdir())
    + list((root / "files/usr/sbin").iterdir())
)
for path in l3_files:
    text = path.read_text(encoding="utf-8")
    for tag in ("[INPUT]:", "[OUTPUT]:", "[POS]:", marker):
        assert tag in text, f"L3 {path} 缺少 {tag}"

print(f"✓ GEB 同构门禁通过（校验 {len(l2_dirs)} 份 L2、{len(l3_files)} 份 L3）")
PY
