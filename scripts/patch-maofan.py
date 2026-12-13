#!/usr/bin/env python3
"""
[INPUT]: 接收单个参数 <package/maofan 根目录>，读取 maofan-data（Makefile/maofan-collector/etc/config/maofan/snapshot.uc/collector.uc/upgrade.uc）与 luci-app-maofan（dashboard.js）
[OUTPUT]: 修复 maofan-collector 0755 权限；优化 snapshot.uc conntrack 9s + accounting 15s 缓存；双端清洗 MTK PPE 32 位流量计数下溢；将 dashboard.js 首页轮询调为 6000ms；全链路屏蔽版本更新检查与在线覆盖升级
[POS]: scripts/ 的 MaoFan 性能、统计清洗、轮询、更新屏蔽与权限修补工具，由 scripts/integrate-packages.sh 调用
[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
"""

import os
import re
import sys
from pathlib import Path

OLD_CONNTRACK_BLOCK = """let conn_by_ip = {};
let has_hw_offload_flows = false;
let raw_ct = fs.readfile('/proc/net/nf_conntrack');
if (raw_ct) {
\tfor (let line in split(raw_ct, '\\n')) {
\t\tif (!has_hw_offload_flows && index(line, '[HW_OFFLOAD]') >= 0)
\t\t\thas_hw_offload_flows = true;
\t\tlet m = match(line, /\\bsrc=([0-9a-fA-F:.]+)\\s+dst=([0-9a-fA-F:.]+)/);
\t\tif (!m)
\t\t\tcontinue;
\t\tlet k1 = canon_ip(m[1]);
\t\tlet k2 = canon_ip(m[2]);
\t\tif (length(k1))
\t\t\tconn_by_ip[k1] = (conn_by_ip[k1] ?? 0) + 1;
\t\tif (length(k2) && k2 != k1)
\t\t\tconn_by_ip[k2] = (conn_by_ip[k2] ?? 0) + 1;
\t}
}"""

NEW_CONNTRACK_BLOCK = """let conn_by_ip = {};
let has_hw_offload_flows = false;
let ct_cache_path = '/tmp/maofan-ct-cache.json';
let ct_cache = parse(fs.readfile(ct_cache_path));
if (type(ct_cache?.ts) == 'int' && (now - ct_cache.ts) >= 0 && (now - ct_cache.ts) < 9 && type(ct_cache.by_ip) == 'object') {
\tconn_by_ip = ct_cache.by_ip;
\thas_hw_offload_flows = !!ct_cache.hw;
} else {
\tlet raw_ct = fs.readfile('/proc/net/nf_conntrack');
\tif (raw_ct) {
\t\thas_hw_offload_flows = index(raw_ct, '[HW_OFFLOAD]') >= 0;
\t\tfor (let line in split(raw_ct, '\\n')) {
\t\t\tlet s0 = index(line, 'src=');
\t\t\tif (s0 < 0)
\t\t\t\tcontinue;
\t\t\tlet tail1 = substr(line, s0 + 4);
\t\t\tlet s1 = index(tail1, ' ');
\t\t\tif (s1 <= 0)
\t\t\t\tcontinue;
\t\t\tlet k1 = substr(tail1, 0, s1);
\t\t\tconn_by_ip[k1] = (conn_by_ip[k1] ?? 0) + 1;
\t\t\tlet tail2 = substr(tail1, s1 + 1);
\t\t\tlet d0 = index(tail2, 'dst=');
\t\t\tif (d0 < 0)
\t\t\t\tcontinue;
\t\t\tlet tail3 = substr(tail2, d0 + 4);
\t\t\tlet d1 = index(tail3, ' ');
\t\t\tif (d1 <= 0)
\t\t\t\tcontinue;
\t\t\tlet k2 = substr(tail3, 0, d1);
\t\t\tif (k2 != k1)
\t\t\t\tconn_by_ip[k2] = (conn_by_ip[k2] ?? 0) + 1;
\t\t}
\t\tlet tmp_ct = ct_cache_path + '.tmp';
\t\tfs.writefile(tmp_ct, sprintf('%J', { ts: now, hw: has_hw_offload_flows, by_ip: conn_by_ip }));
\t\tfs.rename(tmp_ct, ct_cache_path);
\t}
}"""

OLD_SNAPSHOT_ACCOUNTING_BLOCK = """let usage = parse(command('/usr/libexec/maofan-run accounting 2>/dev/null'));
let totals = {};
if (type(usage?.columns) == 'array') {
\tlet cols = {};
\tfor (let i, k in usage.columns)
\t\tcols[k] = +i;
\tfor (let row in usage.data ?? []) {
\t\tlet mac = lc(row[cols.mac] ?? '');
\t\tif (!mac || mac == '00:00:00:00:00:00')
\t\t\tcontinue;
\t\tif (!totals[mac])
\t\t\ttotals[mac] = { rx: 0, tx: 0 };
\t\ttotals[mac].rx += +row[cols.rx_bytes] || 0;
\t\ttotals[mac].tx += +row[cols.tx_bytes] || 0;
\t}
}"""

NEW_SNAPSHOT_ACCOUNTING_BLOCK = """let usage = null;
let totals = {};
let acct_cache_path = '/tmp/maofan-acct-cache.json';
let acct_cache = parse(fs.readfile(acct_cache_path));
if (type(acct_cache?.ts) == 'int' && (now - acct_cache.ts) >= 0 && (now - acct_cache.ts) < 15 && type(acct_cache.totals) == 'object') {
\tusage = acct_cache.ok ? true : null;
\ttotals = acct_cache.totals;
} else {
\tusage = parse(command('/usr/libexec/maofan-run accounting 2>/dev/null'));
\tif (type(usage?.columns) == 'array') {
\t\tlet cols = {};
\t\tfor (let i, k in usage.columns)
\t\t\tcols[k] = +i;
\t\tconst U32_WRAP = 4294967296;
\t\tconst clean_u32 = (bytes, pkts) => {
\t\t\tlet b = +bytes || 0, p = +pkts || 0;
\t\t\tif (p >= U32_WRAP && b >= U32_WRAP && b < p * 40) {
\t\t\t\tlet w = int(p / U32_WRAP);
\t\t\t\tb -= w * U32_WRAP;
\t\t\t\tif (b < 0) b = b % U32_WRAP;
\t\t\t}
\t\t\treturn b > 0 ? b : 0;
\t\t};
\t\tfor (let row in usage.data ?? []) {
\t\t\tlet mac = lc(row[cols.mac] ?? '');
\t\t\tif (!mac || mac == '00:00:00:00:00:00')
\t\t\t\tcontinue;
\t\t\tif (!totals[mac])
\t\t\t\ttotals[mac] = { rx: 0, tx: 0 };
\t\t\ttotals[mac].rx += clean_u32(row[cols.rx_bytes], row[cols.rx_pkts]);
\t\t\ttotals[mac].tx += clean_u32(row[cols.tx_bytes], row[cols.tx_pkts]);
\t\t}
\t}
\tlet tmp_acct = acct_cache_path + '.tmp';
\tfs.writefile(tmp_acct, sprintf('%J', { ts: now, ok: usage != null, totals }));
\tfs.rename(tmp_acct, acct_cache_path);
}"""

OLD_COLLECTOR_ACCOUNTING_BLOCK = """\tlet totals = {};
\tfor (let row in usage.data ?? []) {
\t\tlet mac = lc(row[cols.mac] ?? '');
\t\tif (!mac || mac == '00:00:00:00:00:00')
\t\t\tcontinue;
\t\tif (!totals[mac])
\t\t\ttotals[mac] = { rx: 0, tx: 0 };
\t\ttotals[mac].rx += +row[cols.rx_bytes] || 0;
\t\ttotals[mac].tx += +row[cols.tx_bytes] || 0;
\t}
\treturn totals;"""

NEW_COLLECTOR_ACCOUNTING_BLOCK = """\tlet totals = {};
\tconst U32_WRAP = 4294967296;
\tconst clean_u32 = (bytes, pkts) => {
\t\tlet b = +bytes || 0, p = +pkts || 0;
\t\tif (p >= U32_WRAP && b >= U32_WRAP && b < p * 40) {
\t\t\tlet w = int(p / U32_WRAP);
\t\t\tb -= w * U32_WRAP;
\t\t\tif (b < 0) b = b % U32_WRAP;
\t\t}
\t\treturn b > 0 ? b : 0;
\t};
\tfor (let row in usage.data ?? []) {
\t\tlet mac = lc(row[cols.mac] ?? '');
\t\tif (!mac || mac == '00:00:00:00:00:00')
\t\t\tcontinue;
\t\tif (!totals[mac])
\t\t\ttotals[mac] = { rx: 0, tx: 0 };
\t\ttotals[mac].rx += clean_u32(row[cols.rx_bytes], row[cols.rx_pkts]);
\t\ttotals[mac].tx += clean_u32(row[cols.tx_bytes], row[cols.tx_pkts]);
\t}
\treturn totals;"""

OLD_DASHBOARD_POLL = "schedule(myEpoch !== settingsEpoch ? 80 : 3000);"
NEW_DASHBOARD_POLL = "schedule(myEpoch !== settingsEpoch ? 80 : 6000);"

OLD_CONFIG_UPDATE_BLOCK = """\toption update_check '1'
\toption update_url 'https://mao.fan/openwrt/theme/latest.json'"""

NEW_CONFIG_UPDATE_BLOCK = """\toption update_check '0'
\toption update_url ''"""

OLD_SNAPSHOT_UPDATE_BLOCK = """\tupdate: {
\t\tenabled: (cfg.get('maofan', 'main', 'update_check') ?? '1') != '0',
\t\turl: trim(cfg.get('maofan', 'main', 'update_url') ?? '') || 'https://mao.fan/openwrt/theme/latest.json'
\t},"""

NEW_SNAPSHOT_UPDATE_BLOCK = """\tupdate: {
\t\tenabled: false,
\t\turl: ''
\t},"""

OLD_SNAPSHOT_SETTINGS_UPDATE = "\t\tupdate_check: (cfg.get('maofan', 'main', 'update_check') ?? '1') != '0',"
NEW_SNAPSHOT_SETTINGS_UPDATE = "\t\tupdate_check: false,"

OLD_UPGRADE_START_BLOCK = """if (action == 'start') {
\tlet req = {};"""

NEW_UPGRADE_START_BLOCK = """if (action == 'start') {
\treply({ ok: false, error: '当前固件内置定制补丁版 MaoFan，已禁用在线覆盖升级（请随固件统一更新）' });
\tlet req = {};"""

OLD_DASHBOARD_MAYBE_CHECK = """\tfunction maybeCheckUpdate(cfgObj) {
\t\tif (updateChecked || !cfgObj || cfgObj.enabled === false || !cfgObj.url)
\t\t\treturn;
\t\tupdateChecked = true;
\t\tvar url = String(cfgObj.url).trim();
\t\tif (!/^https?:\\/\\//i.test(url))
\t\t\treturn;

\t\tvar nowMs = Date.now();
\t\ttry {
\t\t\tvar cachedRaw = localStorage.getItem('maofan-update-cache');
\t\t\tif (cachedRaw) {
\t\t\t\tvar cached = JSON.parse(cachedRaw);
\t\t\t\tif (cached && cached.url === url && (nowMs - (cached.ts || 0)) < 86400000) {
\t\t\t\t\tif (cached.info)
\t\t\t\t\t\tapplyUpdateInfo(cached.info);
\t\t\t\t\treturn;
\t\t\t\t}
\t\t\t}
\t\t} catch (e) {}

\t\tif (typeof fetch !== 'function')
\t\t\treturn;

\t\tsetTimeout(function() {
\t\t\tif (stopped)
\t\t\t\treturn;
\t\t\tfetchUpdateInfo(url).then(function(info) {
\t\t\t\tif (info && !stopped)
\t\t\t\t\tapplyUpdateInfo(info);
\t\t\t}).catch(function() {
\t\t\t\t// Quietly ignore offline / 404 / timeout without disturbing the user
\t\t\t});
\t\t}, 1500);
\t}"""

NEW_DASHBOARD_MAYBE_CHECK = """\tfunction maybeCheckUpdate(cfgObj) {
\t\tupdateChecked = true;
\t\ttry { localStorage.removeItem('maofan-update-cache'); } catch (e) {}
\t\tif (ui && ui.updatePill)
\t\t\tui.updatePill.style.display = 'none';
\t}"""

OLD_DASHBOARD_SETTINGS_BODY = """\t\t\tmakeField('登录页壁纸模式', [wpSelect]),
\t\t\tupdLabel,
\t\t\tmsgEl"""

NEW_DASHBOARD_SETTINGS_BODY = """\t\t\tmakeField('登录页壁纸模式', [wpSelect]),
\t\t\tmsgEl"""

OLD_DASHBOARD_FOOT_META = """\t\tvar footMeta = add(el('div', 'mf-set-foot-meta'), [
\t\t\tadd(el('span', 'mf-set-ver-group'), [ghLink, verMeta]),
\t\t\tel('span', 'mf-set-sep', '·'),
\t\t\tcheckUpdBtn,
\t\t\tel('span', 'mf-set-sep', '·'),
\t\t\tsponsorLink
\t\t]);"""

NEW_DASHBOARD_FOOT_META = """\t\tvar footMeta = add(el('div', 'mf-set-foot-meta'), [
\t\t\tadd(el('span', 'mf-set-ver-group'), [ghLink, verMeta]),
\t\t\tel('span', 'mf-set-sep', '·'),
\t\t\tsponsorLink
\t\t]);"""

OLD_DASHBOARD_SAVE_UPDATE = "\t\t\t\t\tupdate_check: !!updCheck.checked"
NEW_DASHBOARD_SAVE_UPDATE = "\t\t\t\t\tupdate_check: false"


def patch_collector_permissions(pkg_dir: Path) -> None:
    init_files = list(pkg_dir.rglob("maofan-collector"))
    if not init_files:
        raise SystemExit(f"ERROR: 未在 {pkg_dir} 中找到 maofan-collector")
    for init_file in init_files:
        if init_file.is_file():
            os.chmod(init_file, 0o755)
            print(f"  [perm] chmod 0755: {init_file}")

    makefile = pkg_dir / "Makefile"
    if not makefile.is_file():
        raise SystemExit(f"ERROR: 缺少 {makefile}")
    text = makefile.read_text(encoding="utf-8")
    updated = re.sub(
        r"\$\(INSTALL_DATA\)(.*maofan-collector)",
        r"$(INSTALL_BIN)\1",
        text,
    )
    if updated != text:
        makefile.write_text(updated, encoding="utf-8")
        print(f"  [makefile] INSTALL_DATA -> INSTALL_BIN: {makefile}")
    else:
        print(f"  [makefile] maofan-collector already INSTALL_BIN or copied via CP: {makefile}")


def patch_snapshot_conntrack(pkg_dir: Path) -> None:
    snapshots = list(pkg_dir.rglob("snapshot.uc"))
    if not snapshots:
        raise SystemExit(f"ERROR: 未在 {pkg_dir} 中找到 snapshot.uc")
    for snap in snapshots:
        text = snap.read_text(encoding="utf-8")
        changed = False
        if NEW_CONNTRACK_BLOCK in text:
            print(f"  [snapshot] conntrack already patched: {snap}")
        elif OLD_CONNTRACK_BLOCK in text:
            text = text.replace(OLD_CONNTRACK_BLOCK, NEW_CONNTRACK_BLOCK, 1)
            changed = True
            print(f"  [snapshot] patched conntrack fast-path + 9s cache: {snap}")
        else:
            raise SystemExit(f"ERROR: {snap} 未命中预期 nf_conntrack 锚点，拒绝静默跳过")

        if NEW_SNAPSHOT_ACCOUNTING_BLOCK in text:
            print(f"  [snapshot] accounting already patched: {snap}")
        elif OLD_SNAPSHOT_ACCOUNTING_BLOCK in text:
            text = text.replace(OLD_SNAPSHOT_ACCOUNTING_BLOCK, NEW_SNAPSHOT_ACCOUNTING_BLOCK, 1)
            changed = True
            print(f"  [snapshot] patched accounting 15s cache + u32 wrap sanitizer: {snap}")
        else:
            raise SystemExit(f"ERROR: {snap} 未命中预期 accounting 锚点，拒绝静默跳过")

        if NEW_SNAPSHOT_UPDATE_BLOCK in text:
            print(f"  [snapshot] update block already disabled: {snap}")
        elif OLD_SNAPSHOT_UPDATE_BLOCK in text:
            text = text.replace(OLD_SNAPSHOT_UPDATE_BLOCK, NEW_SNAPSHOT_UPDATE_BLOCK, 1)
            changed = True
            print(f"  [snapshot] disabled update check metadata: {snap}")
        else:
            raise SystemExit(f"ERROR: {snap} 未命中预期 update 锚点，拒绝静默跳过")

        if NEW_SNAPSHOT_SETTINGS_UPDATE in text:
            print(f"  [snapshot] settings.update_check already disabled: {snap}")
        elif OLD_SNAPSHOT_SETTINGS_UPDATE in text:
            text = text.replace(OLD_SNAPSHOT_SETTINGS_UPDATE, NEW_SNAPSHOT_SETTINGS_UPDATE, 1)
            changed = True
            print(f"  [snapshot] forced settings.update_check = false: {snap}")
        else:
            raise SystemExit(f"ERROR: {snap} 未命中预期 settings.update_check 锚点，拒绝静默跳过")

        if changed:
            snap.write_text(text, encoding="utf-8")


def patch_disable_updates_backend(pkg_dir: Path) -> None:
    cfg_files = [p for p in pkg_dir.rglob("maofan") if p.is_file() and p.parent.name == "config"]
    if not cfg_files:
        raise SystemExit(f"ERROR: 未在 {pkg_dir} 中找到 etc/config/maofan")
    for cfg in cfg_files:
        text = cfg.read_text(encoding="utf-8")
        if NEW_CONFIG_UPDATE_BLOCK in text:
            print(f"  [config] update_check already disabled: {cfg}")
        elif OLD_CONFIG_UPDATE_BLOCK in text:
            cfg.write_text(text.replace(OLD_CONFIG_UPDATE_BLOCK, NEW_CONFIG_UPDATE_BLOCK, 1), encoding="utf-8")
            print(f"  [config] disabled default update_check & update_url: {cfg}")
        else:
            raise SystemExit(f"ERROR: {cfg} 未命中预期 update_check/update_url 锚点，拒绝静默跳过")

    upgrade_files = list(pkg_dir.rglob("upgrade.uc"))
    if not upgrade_files:
        raise SystemExit(f"ERROR: 未在 {pkg_dir} 中找到 upgrade.uc")
    for upg in upgrade_files:
        text = upg.read_text(encoding="utf-8")
        if NEW_UPGRADE_START_BLOCK in text:
            print(f"  [upgrade] online upgrade already blocked: {upg}")
        elif OLD_UPGRADE_START_BLOCK in text:
            upg.write_text(text.replace(OLD_UPGRADE_START_BLOCK, NEW_UPGRADE_START_BLOCK, 1), encoding="utf-8")
            print(f"  [upgrade] blocked online overwrite upgrade in upgrade.uc: {upg}")
        else:
            raise SystemExit(f"ERROR: {upg} 未命中预期 upgrade start 锚点，拒绝静默跳过")


def patch_collector_accounting(pkg_dir: Path) -> None:
    collectors = list(pkg_dir.rglob("collector.uc"))
    if not collectors:
        raise SystemExit(f"ERROR: 未在 {pkg_dir} 中找到 collector.uc")
    for col in collectors:
        text = col.read_text(encoding="utf-8")
        if NEW_COLLECTOR_ACCOUNTING_BLOCK in text:
            print(f"  [collector] accounting already patched: {col}")
            continue
        if OLD_COLLECTOR_ACCOUNTING_BLOCK not in text:
            raise SystemExit(f"ERROR: {col} 未命中预期 read_nlbw_totals 锚点，拒绝静默跳过")
        col.write_text(text.replace(OLD_COLLECTOR_ACCOUNTING_BLOCK, NEW_COLLECTOR_ACCOUNTING_BLOCK, 1), encoding="utf-8")
        print(f"  [collector] patched u32 wrap sanitizer: {col}")


def patch_dashboard_poll(app_dir: Path) -> None:
    dashboards = list(app_dir.rglob("dashboard.js"))
    if not dashboards:
        raise SystemExit(f"ERROR: 未在 {app_dir} 中找到 dashboard.js")
    for dash in dashboards:
        text = dash.read_text(encoding="utf-8")
        changed = False
        if NEW_DASHBOARD_POLL in text:
            print(f"  [dashboard] poll interval already 6000ms: {dash}")
        elif OLD_DASHBOARD_POLL in text:
            text = text.replace(OLD_DASHBOARD_POLL, NEW_DASHBOARD_POLL, 1)
            changed = True
            print(f"  [dashboard] patched poll interval 3000ms -> 6000ms: {dash}")
        else:
            raise SystemExit(f"ERROR: {dash} 未命中预期 3000ms 轮询锚点，拒绝静默跳过")

        for label, old_blk, new_blk in (
            ("maybeCheckUpdate no-op", OLD_DASHBOARD_MAYBE_CHECK, NEW_DASHBOARD_MAYBE_CHECK),
            ("hide settings update toggle", OLD_DASHBOARD_SETTINGS_BODY, NEW_DASHBOARD_SETTINGS_BODY),
            ("hide settings check-update button", OLD_DASHBOARD_FOOT_META, NEW_DASHBOARD_FOOT_META),
            ("force save update_check=false", OLD_DASHBOARD_SAVE_UPDATE, NEW_DASHBOARD_SAVE_UPDATE),
        ):
            if new_blk in text:
                print(f"  [dashboard] already patched ({label}): {dash}")
            elif old_blk in text:
                text = text.replace(old_blk, new_blk, 1)
                changed = True
                print(f"  [dashboard] patched ({label}): {dash}")
            else:
                raise SystemExit(f"ERROR: {dash} 未命中预期更新屏蔽锚点 ({label})，拒绝静默跳过")

        if changed:
            dash.write_text(text, encoding="utf-8")


def main() -> None:
    if len(sys.argv) != 2 or not os.path.isdir(sys.argv[1]):
        print("Usage: patch-maofan.py <maofan-packages-dir>", file=sys.stderr)
        sys.exit(1)
    root_dir = Path(sys.argv[1])
    data_dir = root_dir / "maofan-data"
    app_dir = root_dir / "luci-app-maofan"
    if not data_dir.is_dir() or not app_dir.is_dir():
        raise SystemExit(f"ERROR: {root_dir} 下缺少 maofan-data 或 luci-app-maofan 目录")
    print(f"Patching MaoFan packages: {root_dir}")
    patch_collector_permissions(data_dir)
    patch_snapshot_conntrack(data_dir)
    patch_disable_updates_backend(data_dir)
    patch_collector_accounting(data_dir)
    patch_dashboard_poll(app_dir)
    print("✓ MaoFan 权限、缓存、32 位回绕清洗、6000ms 轮询与屏蔽更新补丁完成")


if __name__ == "__main__":
    main()
