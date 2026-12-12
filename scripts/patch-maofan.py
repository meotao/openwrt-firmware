#!/usr/bin/env python3
"""
[INPUT]: 接收单个参数 <maofan-data 包目录>，读取其 Makefile、init.d/maofan-collector 与 snapshot.uc
[OUTPUT]: 修复 maofan-collector 0755 可执行权限，并优化 snapshot.uc conntrack 统计循环（去正则/expand_ipv6 + 9s 缓存）
[POS]: scripts/ 的 MaoFan 性能与权限修补工具，由 scripts/integrate-packages.sh 调用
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
        if NEW_CONNTRACK_BLOCK in text:
            print(f"  [snapshot] already patched: {snap}")
            continue
        if OLD_CONNTRACK_BLOCK not in text:
            raise SystemExit(f"ERROR: {snap} 未命中预期 nf_conntrack 锚点，拒绝静默跳过")
        snap.write_text(text.replace(OLD_CONNTRACK_BLOCK, NEW_CONNTRACK_BLOCK, 1), encoding="utf-8")
        print(f"  [snapshot] patched conntrack fast-path + 9s cache: {snap}")


def main() -> None:
    if len(sys.argv) != 2 or not os.path.isdir(sys.argv[1]):
        print("Usage: patch-maofan.py <maofan-data-pkg-dir>", file=sys.stderr)
        sys.exit(1)
    pkg_dir = Path(sys.argv[1])
    print(f"Patching MaoFan package: {pkg_dir}")
    patch_collector_permissions(pkg_dir)
    patch_snapshot_conntrack(pkg_dir)
    print("✓ MaoFan 权限与 snapshot.uc 性能优化完成")


if __name__ == "__main__":
    main()
