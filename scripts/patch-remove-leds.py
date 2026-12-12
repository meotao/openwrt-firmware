#!/usr/bin/env python3
"""
[INPUT]: 接收单个参数 <luci-mod-system 目录>，读取其 menu.d/luci-mod-system.json、rpcd/acl.d/luci-mod-system.json 与 htdocs 视图文件
[OUTPUT]: 原地移除 LuCI LED 配置菜单入口（admin/system/leds）、前端视图（leds.js 与 led-trigger/）及未使用的 getLEDs ACL
[POS]: scripts/ 的 LuCI 系统精简修补工具，由 scripts/patch-feeds.sh 调用
[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
"""

import json
import os
import shutil
import sys


def patch_menu(menu_path: str) -> bool:
    if not os.path.isfile(menu_path):
        raise SystemExit(f"ERROR: 缺少 {menu_path}")
    with open(menu_path, encoding="utf-8") as f:
        data = json.load(f)
    if "admin/system/leds" not in data:
        print(f"  [menu] already removed: {menu_path}")
        return False
    del data["admin/system/leds"]
    with open(menu_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent="\t", ensure_ascii=False)
        f.write("\n")
    print(f"  [menu] removed admin/system/leds: {menu_path}")
    return True


def patch_acl(acl_path: str) -> bool:
    if not os.path.isfile(acl_path):
        return False
    with open(acl_path, encoding="utf-8") as f:
        data = json.load(f)
    changed = False
    for section in data.values():
        if not isinstance(section, dict):
            continue
        for perm in ("read", "write"):
            ubus = section.get(perm, {}).get("ubus", {})
            if isinstance(ubus, dict) and isinstance(ubus.get("luci"), list):
                if "getLEDs" in ubus["luci"]:
                    ubus["luci"] = [m for m in ubus["luci"] if m != "getLEDs"]
                    changed = True
    if not changed:
        print(f"  [acl] no getLEDs entry: {acl_path}")
        return False
    with open(acl_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent="\t", ensure_ascii=False)
        f.write("\n")
    print(f"  [acl] removed getLEDs: {acl_path}")
    return True


def remove_views(mod_dir: str) -> bool:
    removed = False
    leds_js = os.path.join(mod_dir, "htdocs", "luci-static", "resources", "view", "system", "leds.js")
    led_trigger_dir = os.path.join(mod_dir, "htdocs", "luci-static", "resources", "view", "system", "led-trigger")
    if os.path.isfile(leds_js):
        os.remove(leds_js)
        print(f"  [view] removed file: {leds_js}")
        removed = True
    if os.path.isdir(led_trigger_dir):
        shutil.rmtree(led_trigger_dir)
        print(f"  [view] removed dir: {led_trigger_dir}")
        removed = True
    return removed


def patch_dir(mod_dir: str) -> None:
    print(f"Removing LuCI LED configuration from: {mod_dir}")
    menu_path = os.path.join(mod_dir, "root", "usr", "share", "luci", "menu.d", "luci-mod-system.json")
    acl_path = os.path.join(mod_dir, "root", "usr", "share", "rpcd", "acl.d", "luci-mod-system.json")
    patch_menu(menu_path)
    patch_acl(acl_path)
    remove_views(mod_dir)

    # 终态强断言：确保菜单项、视图与触发器插件均已彻底删除
    with open(menu_path, encoding="utf-8") as f:
        final_menu = json.load(f)
    if "admin/system/leds" in final_menu:
        raise SystemExit("ERROR: admin/system/leds 移除校验失败")
    for leftover in (
        os.path.join(mod_dir, "htdocs", "luci-static", "resources", "view", "system", "leds.js"),
        os.path.join(mod_dir, "htdocs", "luci-static", "resources", "view", "system", "led-trigger"),
    ):
        if os.path.exists(leftover):
            raise SystemExit(f"ERROR: LED 残留未删除: {leftover}")
    print("  ✓ LuCI LED configuration removed cleanly")


if __name__ == "__main__":
    if len(sys.argv) < 2 or not os.path.isdir(sys.argv[1]):
        print("Usage: patch-remove-leds.py <luci-mod-system-dir>", file=sys.stderr)
        sys.exit(1)
    patch_dir(sys.argv[1])
