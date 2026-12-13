#!/usr/bin/env bash
# [INPUT]: 依赖 scripts/versions.env、scripts/patch-ttyd-menu.py、scripts/patch-remove-leds.py 与 scripts/patch-rax3000m-emmc.py；参数为 <openwrt_dir>
# [OUTPUT]: 更新 feeds、修补 Rust/OpenClash/libxcrypt/sbwml golang/ttyd/vlmcsd 标签、移除 LuCI LED 配置、降级 miniupnpd CGNAT 告警日志并注入 cmcc_rax3000m-emmc (.bin) 机型后执行 feeds install
# [POS]: scripts/ 的 feeds 更新与已知构建缺陷修补器
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/versions.env
source "${SCRIPT_DIR}/versions.env"

OPENWRT_DIR="$(cd "${1:?Usage: patch-feeds.sh <openwrt_dir>}" && pwd)"
cd "${OPENWRT_DIR}"

echo "=== 1. 更新 feeds ==="
./scripts/feeds update -a

echo "=== Patch A: Rust download-ci-llvm=false ==="
RUST_MK="feeds/packages/lang/rust/Makefile"
if [ -f "${RUST_MK}" ]; then
  sed -i 's/download-ci-llvm=true/download-ci-llvm=false/g' "${RUST_MK}"
  echo "✓ Rust patched"
fi

echo "=== Patch B: OpenClash 移除 shadowsocks-rust 强制依赖 ==="
OPENCLASH_MK="feeds/luci/applications/luci-app-openclash/Makefile"
if [ -f "${OPENCLASH_MK}" ]; then
  sed -i '/shadowsocks[-_]rust/Id' "${OPENCLASH_MK}"
  echo "✓ OpenClash shadowsocks-rust dependency removed"
fi

echo "=== Patch C: libxcrypt ${LIBXCRYPT_VERSION} + PKG_FORTIFY_SOURCE:=0 ==="
LIBXCRYPT_MK="feeds/packages/libs/libxcrypt/Makefile"
if [ -f "${LIBXCRYPT_MK}" ]; then
  sed -i "s/^PKG_VERSION:=.*/PKG_VERSION:=${LIBXCRYPT_VERSION}/" "${LIBXCRYPT_MK}"
  sed -i "s/^PKG_HASH:=.*/PKG_HASH:=${LIBXCRYPT_HASH}/" "${LIBXCRYPT_MK}"
  if ! grep -q '^PKG_FORTIFY_SOURCE' "${LIBXCRYPT_MK}"; then
    sed -i '/^include.*package\.mk/i PKG_FORTIFY_SOURCE:=0' "${LIBXCRYPT_MK}"
  fi
  PATCHED_VER="$(grep '^PKG_VERSION:=' "${LIBXCRYPT_MK}" | head -1 | cut -d '=' -f 2)"
  if [ "${PATCHED_VER}" != "${LIBXCRYPT_VERSION}" ]; then
    echo "ERROR: libxcrypt 版本修补失败，当前值: ${PATCHED_VER}" >&2
    exit 1
  fi
  echo "✓ libxcrypt -> ${PATCHED_VER}"
fi

echo "=== Patch D: 替换为 sbwml golang ==="
rm -rf feeds/packages/lang/golang
git clone --depth=1 "${SBWML_GOLANG_REPO}" feeds/packages/lang/golang
echo "✓ golang replaced"

echo "=== Patch E: ttyd 菜单归入服务 ==="
if [ -d "feeds/luci/applications/luci-app-ttyd" ]; then
  python3 "${SCRIPT_DIR}/patch-ttyd-menu.py" "feeds/luci/applications/luci-app-ttyd"
fi

echo "=== Patch F: Vlmcsd KMS 服务器改名为 KMS 服务器 ==="
VLMCSD_PO="feeds/luci/applications/luci-app-vlmcsd/po/zh_Hans/vlmcsd.po"
if [ -f "${VLMCSD_PO}" ]; then
  sed -i 's/^msgstr "Vlmcsd KMS 服务器"$/msgstr "KMS 服务器"/' "${VLMCSD_PO}"
  sed -i 's/^msgstr "启用 Vlmcsd KMS 服务器"$/msgstr "启用 KMS 服务器"/' "${VLMCSD_PO}"
  grep -q '^msgstr "KMS 服务器"$' "${VLMCSD_PO}" || {
    echo "ERROR: vlmcsd 中文标签改名校验失败: ${VLMCSD_PO}" >&2
    exit 1
  }
  echo "✓ vlmcsd 中文标签已调整为 KMS 服务器"
else
  echo "ERROR: 未找到 luci-app-vlmcsd 中文翻译文件: ${VLMCSD_PO}" >&2
  exit 1
fi

echo "=== Patch G: 完整移除 LuCI LED 配置菜单与视图 ==="
if [ -d "feeds/luci/modules/luci-mod-system" ]; then
  python3 "${SCRIPT_DIR}/patch-remove-leds.py" "feeds/luci/modules/luci-mod-system"
else
  echo "ERROR: 未找到 feeds/luci/modules/luci-mod-system" >&2
  exit 1
fi

echo "=== Patch H: miniupnpd CGNAT/私网 GetExternalIPAddress 告警降级为 LOG_DEBUG ==="
MINIUPNPD_PATCH_DIR="feeds/packages/net/miniupnpd/patches"
if [ -d "${MINIUPNPD_PATCH_DIR}" ]; then
  cat << 'EOF' > "${MINIUPNPD_PATCH_DIR}/045-quiet-private-ext-ip-log.patch"
--- a/upnpsoap.c
+++ b/upnpsoap.c
@@ -371,7 +371,7 @@ GetExternalIPAddress(struct upnphttp * h
 			ext_ip_addr[0] = '\0';
 		} else if (addr_is_reserved(&addr)) {
 			if (GETFLAG(ALLOWPRIVATEIPV4MASK)) {
-				syslog(LOG_WARNING, "IGNORED : private/reserved address %s is not suitable for external IP", ext_ip_addr);
+				syslog(LOG_DEBUG, "IGNORED : private/reserved address %s is not suitable for external IP", ext_ip_addr);
 			} else {
 				syslog(LOG_NOTICE, "private/reserved address %s is not suitable for external IP", ext_ip_addr);
 				ext_ip_addr[0] = '\0';
EOF
  grep -q 'syslog(LOG_DEBUG, "IGNORED : private/reserved address' "${MINIUPNPD_PATCH_DIR}/045-quiet-private-ext-ip-log.patch"
  echo "✓ miniupnpd CGNAT 告警降级补丁已写入: ${MINIUPNPD_PATCH_DIR}/045-quiet-private-ext-ip-log.patch"
else
  echo "ERROR: 未找到 miniupnpd 补丁目录: ${MINIUPNPD_PATCH_DIR}" >&2
  exit 1
fi

echo "=== Patch I: 注入 CMCC RAX3000M eMMC (hanwckf/Kwrt 7 分区 .bin) 机型 ==="
python3 "${SCRIPT_DIR}/patch-rax3000m-emmc.py" "${OPENWRT_DIR}"

echo "=== 2. 安装 feeds（应用补丁后生成干净包索引） ==="
./scripts/feeds install -a
echo "✓ feeds 补丁与安装全部完成"
