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
for posix_file in files/etc/uci-defaults/* files/etc/hotplug.d/iface/* files/etc/hotplug.d/ntp/* files/usr/sbin/*; do
  sh -n "${posix_file}"
done
python3 -m py_compile scripts/patch-ttyd-menu.py scripts/patch-maofan.py scripts/patch-remove-leds.py scripts/patch-rax3000m-emmc.py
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

echo "=== [3/6] 已删除包残留门禁（quickstart / adguardhome / argon / istore / oaf） ==="
if grep -rnE 'CONFIG_PACKAGE_(quickstart|luci-app-quickstart|luci-i18n-quickstart|luci-app-adguardhome|adguardhome|luci-theme-argon|luci-app-argon-config|luci-app-store|luci-app-oaf|luci-i18n-oaf-zh-cn|kmod-oaf|appfilter).*(=y)' configs/; then
  echo "ERROR: configs/ 中残留已删除包启用项" >&2
  exit 1
fi
if grep -rnE 'luci-theme-argon|luci-app-argon-config|luci-app-adguardhome|luci-app-quickstart|luci-app-store|nas-packages|linkease/istore|luci-app-oaf|kmod-oaf|OpenAppFilter|OAF_REPO' scripts/ .github/workflows/ files/ | grep -vE 'verify-repo\.sh|assemble-config\.sh'; then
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
grep -q '^CONFIG_TARGET_mediatek_filogic_DEVICE_cmcc_rax3000m-emmc=y$' configs/devices/rax3000m-emmc.config || {
  echo "ERROR: configs/devices/rax3000m-emmc.config 缺少 CONFIG_TARGET_mediatek_filogic_DEVICE_cmcc_rax3000m-emmc=y" >&2
  exit 1
}
grep -qF '*cmcc_rax3000m-emmc*sysupgrade*.bin' scripts/collect-artifacts.sh || {
  echo "ERROR: scripts/collect-artifacts.sh 缺少 cmcc_rax3000m-emmc sysupgrade.bin 校验" >&2
  exit 1
}
grep -q '^CONFIG_PACKAGE_bmgsw=y$' configs/devices/seed-ac2.config || {
  echo "ERROR: configs/devices/seed-ac2.config 缺少 CONFIG_PACKAGE_bmgsw=y" >&2
  exit 1
}
for ac2_off in \
  '# CONFIG_PACKAGE_wpad-openssl is not set' \
  '# CONFIG_PACKAGE_hostapd-common is not set'; do
  grep -q "^${ac2_off}$" configs/devices/seed-ac2.config || {
    echo "ERROR: configs/devices/seed-ac2.config 缺少 ${ac2_off}" >&2
    exit 1
  }
done
grep -q '^net\.core\.rmem_max=2097152$' files/etc/sysctl.d/99-router-tuning.conf || {
  echo "ERROR: files/etc/sysctl.d/99-router-tuning.conf 缺少 net.core.rmem_max=2097152" >&2
  exit 1
}
for coexist_rule in \
  "sfe_flow='0'" \
  "hw_flow='1'" \
  "/etc/init.d/openclash disable" \
  "rpcd.@rpcd[0].timeout='90'" \
  "dhcp.@dnsmasq[0].dns_redirect='0'" \
  ".geodata-needs-touch"; do
  grep -qF "${coexist_rule}" files/etc/uci-defaults/94-proxy-coexistence || {
    echo "ERROR: 94-proxy-coexistence 缺少关键项: ${coexist_rule}" >&2
    exit 1
  }
done
for oc_rule in \
  "enable='0'" \
  "en_mode='fake-ip'" \
  "china_ip_route='1'" \
  "ipv6_enable='1'" \
  "fakeip_range6='2001:2::1/64'" \
  "china_ip6_route='1'" \
  "geo_auto_update='1'" \
  "chnr_auto_update='1'" \
  "github_address_mod='https://testingcf.jsdelivr.net/'" \
  "enable_custom_dns='1'" \
  "append_wan_dns='1'" \
  "store_fakeip='1'" \
  "custom_fakeip_filter='1'" \
  "enable_tcp_concurrent='1'" \
  "enable_unified_delay='1'" \
  "enable_geoip_dat='1'" \
  "enable_meta_sniffer='1'" \
  "enable_meta_sniffer_custom='1'"; do
  grep -qF "${oc_rule}" files/etc/uci-defaults/95-openclash-aethersailor || {
    echo "ERROR: 95-openclash-aethersailor 缺少关键项: ${oc_rule}" >&2
    exit 1
  }
done
for svc_rule in \
  "vlmcsd.config.enabled='1'" \
  "vlmcsd.config.auto_activate='1'" \
  "/etc/init.d/vlmcsd enable" \
  "upnpd.config.enabled='1'" \
  "/etc/init.d/miniupnpd enable" \
  "nlbwmon.@nlbwmon[0].netlink_buffer_size='2097152'" \
  "system.@system[0].log_size='256'"; do
  grep -qF "${svc_rule}" files/etc/uci-defaults/96-services-defaults || {
    echo "ERROR: 96-services-defaults 缺少关键项: ${svc_rule}" >&2
    exit 1
  }
done
grep -qF 'msgstr "Turbo ACC"' scripts/integrate-turboacc.sh || {
  echo "ERROR: scripts/integrate-turboacc.sh 缺少 Turbo ACC 改名补丁" >&2
  exit 1
}
for feed_patch in \
  'msgstr "KMS 服务器"' \
  'patch-remove-leds.py' \
  'patch-rax3000m-emmc.py' \
  '045-quiet-private-ext-ip-log.patch'; do
  grep -qF "${feed_patch}" scripts/patch-feeds.sh || {
    echo "ERROR: scripts/patch-feeds.sh 缺少关键补丁: ${feed_patch}" >&2
    exit 1
  }
done
for os_preset in \
  'data["disable_udp_quic"] = True' \
  'data["china_ip_bypass"] = True' \
  'data.pop("block_apple_private_relay", None)' \
  'guard["fail_closed"] = True' \
  'guard["webrtc_mode"] = "off"'; do
  grep -qF "${os_preset}" scripts/integrate-packages.sh || {
    echo "ERROR: scripts/integrate-packages.sh 缺少 OpenSurge 分流保护预置项: ${os_preset}" >&2
    exit 1
  }
done
grep -q 'stratum' files/etc/hotplug.d/ntp/96-pkg-mirror || {
  echo "ERROR: files/etc/hotplug.d/ntp/96-pkg-mirror 缺少 stratum 触发逻辑" >&2
  exit 1
}
grep -q '.geodata-needs-touch' files/etc/hotplug.d/ntp/97-opensurge-geodata-mtime || {
  echo "ERROR: files/etc/hotplug.d/ntp/97-opensurge-geodata-mtime 缺少预置时间戳标记检查" >&2
  exit 1
}
for maofan_rule in \
  "maofan-ct-cache.json" \
  "maofan-acct-cache.json" \
  "U32_WRAP = 4294967296" \
  "schedule(myEpoch !== settingsEpoch ? 80 : 6000);" \
  "patch_disable_updates_backend" \
  "NEW_SNAPSHOT_UPDATE_BLOCK" \
  "NEW_DASHBOARD_MAYBE_CHECK" \
  "NEW_UPGRADE_START_BLOCK"; do
  grep -qF "${maofan_rule}" scripts/patch-maofan.py || {
    echo "ERROR: scripts/patch-maofan.py 缺少关键补丁项: ${maofan_rule}" >&2
    exit 1
  }
done
for dead_feed in beeconmini_apps video; do
  grep -q "${dead_feed}" files/etc/uci-defaults/93-pkg-mirror || {
    echo "ERROR: 93-pkg-mirror 缺少失效 feed 清理项: ${dead_feed}" >&2
    exit 1
  }
done
for asset_var in \
  OPENSURGE_GEO_MMDB_URL \
  OPENSURGE_GEO_ASN_URL \
  OPENSURGE_GEO_IP_URL \
  OPENSURGE_GEO_SITE_URL \
  OPENSURGE_ADS_MRS_URL; do
  if [ -z "${!asset_var:-}" ]; then
    echo "ERROR: scripts/versions.env 缺少 ${asset_var}" >&2
    exit 1
  fi
done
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
    + list((root / "files/etc/hotplug.d/ntp").iterdir())
    + list((root / "files/etc/sysctl.d").iterdir())
    + list((root / "files/usr/sbin").iterdir())
)
for path in l3_files:
    text = path.read_text(encoding="utf-8")
    for tag in ("[INPUT]:", "[OUTPUT]:", "[POS]:", marker):
        assert tag in text, f"L3 {path} 缺少 {tag}"

print(f"✓ GEB 同构门禁通过（校验 {len(l2_dirs)} 份 L2、{len(l3_files)} 份 L3）")
PY
