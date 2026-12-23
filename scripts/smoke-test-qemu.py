#!/usr/bin/env python3
"""
[INPUT]: 接收 x86-64 squashfs-combined 镜像路径（.img 或 .img.gz），读取 scripts/versions.env 获取目标版本与 Vermagic
[OUTPUT]: 启动 QEMU（自动启用 KVM 或回退 TCG）挂双 e1000 网卡验证内核、uci-defaults、FlowCone eBPF TCX、MaoFan、OpenFlow、kmods、qemu-ga 与 LuCI HTTP 全链路
[POS]: 25.12-x86-64 分支的构建后真核自动冒烟门禁脚本，由 build-firmware.yml 在发布前执行
[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
"""

import argparse
import gzip
import http.cookiejar
import json
import os
import platform
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path


def parse_versions_env(path: Path) -> dict[str, str]:
    env: dict[str, str] = {}
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        env[k.strip()] = v.strip().strip('"').strip("'")
    return env


def pick_free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


class SerialConsole:
    def __init__(self, sock_path: str):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.connect(sock_path)
        self.sock.settimeout(1.0)

    def close(self) -> None:
        try:
            self.sock.close()
        except OSError:
            pass

    def wait_prompt(self, timeout: float) -> None:
        deadline = time.time() + timeout
        buf = ""
        while time.time() < deadline:
            try:
                self.sock.sendall(b"\n")
            except OSError:
                time.sleep(1.0)
                continue
            step_end = time.time() + 2.0
            while time.time() < step_end:
                try:
                    chunk = self.sock.recv(8192)
                    if chunk:
                        buf += chunk.decode("utf-8", "ignore")
                        if "root@" in buf and ":~#" in buf:
                            # 关闭回显并压低内核控制台日志级别，避免 printk 混入命令输出与 JSON
                            self.sock.sendall(b"stty -echo; dmesg -n 1\n")
                            time.sleep(0.3)
                            try:
                                while self.sock.recv(8192):
                                    pass
                            except socket.timeout:
                                pass
                            return
                except socket.timeout:
                    break
        raise RuntimeError(f"等待串口 shell 提示符超时 ({timeout:.0f}s)")

    def run(self, cmd: str, timeout: float = 30.0) -> str:
        nonce = str(int(time.time() * 1000000))
        beg = f"__BEG_{nonce}__"
        end = f"__END_{nonce}__"
        payload = (
            f"printf '\\n%s%s\\n' '__BEG_' '{nonce}__'; "
            f"{{ {cmd}; }}; "
            f"printf '\\n%s%s\\n' '__END_' '{nonce}__'\n"
        )
        self.sock.sendall(payload.encode("utf-8"))
        buf = ""
        deadline = time.time() + timeout
        while time.time() < deadline:
            try:
                chunk = self.sock.recv(8192)
                if chunk:
                    buf += chunk.decode("utf-8", "ignore")
                    if end in buf:
                        break
            except socket.timeout:
                pass
        if beg not in buf or end not in buf:
            raise RuntimeError(f"串口命令执行超时 ({timeout:.0f}s): {cmd[:80]}")
        body = buf.split(beg, 1)[1].split(end, 1)[0]
        body = re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", body)
        lines = [ln.rstrip("\r") for ln in body.splitlines()]
        return "\n".join(lines).strip()


def run_http_checks(port: int, expect_openflow: bool = True) -> None:
    cj = http.cookiejar.CookieJar()
    opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(cj))
    base = f"http://127.0.0.1:{port}"

    # 1. 未登录访问 LuCI 应返回 403 且包含 MaoFan 主题标记
    try:
        resp = opener.open(f"{base}/cgi-bin/luci/", timeout=10)
        code, html = resp.getcode(), resp.read().decode("utf-8", "ignore")
    except urllib.error.HTTPError as e:
        code, html = e.code, e.read().decode("utf-8", "ignore")
    assert code in (200, 403), f"LuCI 登录页异常状态码: {code}"
    assert "maofan" in html.lower(), "LuCI 登录页未命中 MaoFan 主题"

    # 2. root 空密码登录
    data = urllib.parse.urlencode({"luci_username": "root", "luci_password": ""}).encode()
    req = urllib.request.Request(f"{base}/cgi-bin/luci/", data=data)
    resp2 = opener.open(req, timeout=10)
    assert resp2.getcode() == 200, f"LuCI 登录失败: HTTP {resp2.getcode()}"
    assert any(c.name.startswith("sysauth") for c in cj), "LuCI 登录后未签发 sysauth cookie"

    # 3. 必选页面 200
    required_paths = [
        "/cgi-bin/luci/admin/status/overview",
        "/cgi-bin/luci/admin/network/flowcone",
        "/cgi-bin/luci/admin/services/openclash",
        "/cgi-bin/luci/admin/services/ttyd",
        "/cgi-bin/luci/admin/services/vlmcsd",
        "/cgi-bin/luci/admin/services/upnp",
    ]
    removed_paths = [
        "/cgi-bin/luci/admin/system/leds",
        "/cgi-bin/luci/admin/services/appfilter",
        "/cgi-bin/luci/admin/network/turboacc",
        "/cgi-bin/luci/admin/services/opensurge",
    ]
    if expect_openflow:
        required_paths.append("/cgi-bin/luci/admin/services/openflow")
    else:
        removed_paths.append("/cgi-bin/luci/admin/services/openflow")

    for path in required_paths:
        r = opener.open(base + path, timeout=10)
        assert r.getcode() == 200, f"LuCI 必选页面异常: {path} -> {r.getcode()}"

    # 4. 已移除/未集成页面必须 404
    for path in removed_paths:
        try:
            r = opener.open(base + path, timeout=10)
            raise AssertionError(f"已移除页面不应返回 {r.getcode()}: {path}")
        except urllib.error.HTTPError as e:
            assert e.code == 404, f"已移除页面应返回 404，实际 {e.code}: {path}"


def main() -> None:
    parser = argparse.ArgumentParser(description="QEMU 真核自动冒烟门禁 (x86-64 + FlowCone)")
    parser.add_argument("image", help="squashfs-combined.img 或 .img.gz 路径")
    parser.add_argument("--boot-timeout", type=int, default=0, help="串口开机超时秒数（默认 KVM=90 / TCG=180）")
    parser.add_argument("--no-strict-new", action="store_true", help="跳过对旧版镜像尚未包含的 qemu-ga/kmods 新增项检查（仅用于历史镜像回放）")
    args = parser.parse_args()

    img_path = Path(args.image).resolve()
    if not img_path.is_file():
        raise SystemExit(f"ERROR: 镜像不存在: {img_path}")

    for tool in ("qemu-system-x86_64", "qemu-img"):
        if not shutil.which(tool):
            raise SystemExit(f"ERROR: 缺少宿主机工具 {tool}")

    repo_root = Path(__file__).resolve().parent.parent
    ver_env = parse_versions_env(repo_root / "scripts/versions.env")
    expected_rel = ver_env["IMMORTALWRT_BRANCH"].lstrip("v")
    expected_vermagic = ver_env["VERMAGIC_X86_64"]

    use_kvm = platform.machine() == "x86_64" and os.access("/dev/kvm", os.R_OK | os.W_OK)
    boot_timeout = args.boot_timeout or (90 if use_kvm else 180)
    http_port = pick_free_port()
    sock_path = f"/tmp/owrt-smoke-{os.getpid()}.sock"

    print(f"=== 启动 x86-64 QEMU 冒烟测试 | mode={'KVM' if use_kvm else 'TCG'} | port={http_port} ===")
    print(f"    image={img_path.name} | expected={expected_rel} | vermagic={expected_vermagic[:8]}")

    proc = None
    console = None
    serial_log = None
    try:
        with tempfile.TemporaryDirectory(prefix="owrt-smoke-") as tmp:
            tmp_dir = Path(tmp)
            raw_img = tmp_dir / "firmware.img"
            overlay = tmp_dir / "overlay.qcow2"
            serial_log = tmp_dir / "serial.log"

            if img_path.suffix == ".gz":
                with gzip.open(img_path, "rb") as src, open(raw_img, "wb") as dst:
                    shutil.copyfileobj(src, dst)
            else:
                shutil.copy2(img_path, raw_img)

            subprocess.run(
                ["qemu-img", "create", "-f", "qcow2", "-b", str(raw_img), "-F", "raw", str(overlay)],
                check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
            )

            qemu_cmd = [
                "qemu-system-x86_64",
                "-machine", "pc",
                "-smp", "2",
                "-m", "1024",
                "-display", "none",
                "-drive", f"file={overlay},format=qcow2,if=ide",
                "-netdev", f"user,id=lan,net=192.168.88.0/24,host=192.168.88.2,dhcpstart=192.168.88.100,hostfwd=tcp:127.0.0.1:{http_port}-192.168.88.1:80",
                "-device", "e1000,netdev=lan,mac=52:54:00:12:34:56",
                "-netdev", "user,id=wan,net=10.0.2.0/24",
                "-device", "e1000,netdev=wan,mac=52:54:00:12:34:57",
                "-chardev", f"socket,id=ser0,path={sock_path},server=on,wait=off,logfile={serial_log}",
                "-serial", "chardev:ser0",
            ]
            if use_kvm:
                qemu_cmd[1:1] = ["-enable-kvm", "-cpu", "host"]
            else:
                qemu_cmd[1:1] = ["-cpu", "max"]

            if os.path.exists(sock_path):
                os.unlink(sock_path)

            proc = subprocess.Popen(qemu_cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)

            # 等待串口 Unix socket 就绪
            for _ in range(40):
                if os.path.exists(sock_path):
                    break
                if proc.poll() is not None:
                    raise RuntimeError(f"QEMU 启动即退出: {proc.stderr.read().decode('utf-8', 'ignore')}")
                time.sleep(0.25)
            else:
                raise RuntimeError("QEMU 串口 socket 未创建")

            console = SerialConsole(sock_path)
            t0 = time.time()
            console.wait_prompt(boot_timeout)
            print(f"✓ [1/9] 系统开机与串口就绪 ({time.time() - t0:.1f}s)")

            # 等待 uci-defaults 全量执行完毕且 netifd/procd 拉起 br-lan 与核心服务（最长 60s）
            deadline = time.time() + 60
            last_state = ""
            while time.time() < deadline:
                left = console.run("ls -A /etc/uci-defaults 2>/dev/null || true")
                lan_ip = console.run("ip -4 -br addr show br-lan 2>/dev/null || true")
                uhttpd_up = console.run("/etc/init.d/uhttpd running && /etc/init.d/vlmcsd running && echo READY || echo WAIT")
                last_state = f"uci_defaults={left!r} br-lan={lan_ip!r} svc={uhttpd_up!r}"
                if not left.strip() and "192.168.88.1/24" in lan_ip and uhttpd_up.strip() == "READY":
                    break
                time.sleep(2)
            else:
                raise AssertionError(f"系统初始化或网络服务未在 60s 内就绪: {last_state}")
            print("✓ [2/9] /etc/uci-defaults 全量执行并自清，br-lan 与基础服务就绪")

            # 系统版本、内核、dmesg 零崩溃
            uname = console.run("uname -r")
            rel = console.run("cat /etc/openwrt_release")
            assert uname.startswith("6.12."), f"内核版本异常: {uname}"
            assert f"DISTRIB_RELEASE='{expected_rel}'" in rel, f"发行版本不匹配: {rel}"
            bad_dmesg = console.run("dmesg | grep -iE 'Oops|BUG:|Call Trace|Kernel panic|segfault' || true")
            assert not bad_dmesg.strip(), f"dmesg 出现内核严重异常:\n{bad_dmesg}"
            print(f"✓ [3/9] 内核 {uname} / ImmortalWrt {expected_rel} 且 dmesg 零崩溃")

            # 禁包零残留
            forb = console.run("apk list -I 2>/dev/null | grep -iE 'oaf|appfilter|turboacc|shortcut|sfe|argon|quickstart|adguardhome' || true")
            assert not forb.strip(), f"发现已移除/禁止包残留:\n{forb}"
            print("✓ [4/9] OAF / TurboACC / SFE / Argon 等禁包零残留")

            # 网络、防火墙、BBR、qemu-ga、kmods
            lan_ip = console.run("ip -4 -br addr show br-lan")
            assert "192.168.88.1/24" in lan_ip, f"br-lan IP 异常: {lan_ip}"
            fw = console.run("uci show firewall.@defaults[0]")
            for expect in (
                "flow_offloading='1'",
                "flow_offloading_hw='0'",
                "fullcone='0'",
                "fullcone6='0'",
                "nat6='0'",
            ):
                assert expect in fw, f"firewall 默认配置缺少 {expect}:\n{fw}"
            bbr = console.run("sysctl -n net.ipv4.tcp_congestion_control")
            rmem = console.run("sysctl -n net.core.rmem_max")
            wmem = console.run("sysctl -n net.core.wmem_max")
            ct_max = console.run("sysctl -n net.netfilter.nf_conntrack_max")
            ct_buckets = console.run("sysctl -n net.netfilter.nf_conntrack_buckets")
            assert bbr.strip() == "bbr", f"BBR 未生效: {bbr}"
            assert rmem.strip() == "4194304", f"rmem_max 异常: {rmem}"
            assert wmem.strip() == "4194304", f"wmem_max 异常: {wmem}"
            assert int(ct_max.strip()) >= 65536, f"nf_conntrack_max 低于 65536 下限: {ct_max}"
            assert int(ct_buckets.strip()) >= 16384, f"nf_conntrack_buckets 低于 16384 下限: {ct_buckets}"

            if not args.no_strict_new:
                time.sleep(6)
                qga_err = console.run("logread | grep -E 'qemu-ga.*error opening channel' || true")
                assert not qga_err.strip(), f"qemu-ga 在无 virtio-serial 通道时刷屏报错:\n{qga_err}"
                feeds = console.run("cat /etc/apk/repositories.d/distfeeds.list")
                assert f"/targets/x86/64/kmods/" in feeds and expected_vermagic in feeds, \
                    f"distfeeds.list 缺少匹配 {expected_vermagic} 的官方 kmods 源行:\n{feeds}"
            print("✓ [5/9] LAN / fw4 / BBR / 4MB rmem+wmem / conntrack 下限 / qemu-ga 静默 / 官方 kmods 源校验通过")

            # 配置 eth1 为 WAN DHCP，验证 FlowCone eBPF TCX 真核挂载
            console.run(
                "ping -c 1 -W 2 192.168.88.2 >/dev/null 2>&1 || true; "
                "uci set network.wan=interface; "
                "uci set network.wan.device='eth1'; "
                "uci set network.wan.proto='dhcp'; "
                "uci commit network; "
                "/etc/init.d/network reload"
            )
            wan_ready = False
            for _ in range(15):
                wan_ip = console.run("ip -4 -br addr show eth1")
                if "10.0.2." in wan_ip:
                    wan_ready = True
                    break
                time.sleep(1)
            assert wan_ready, "WAN eth1 未能通过 DHCP 获取地址"

            console.run("/etc/init.d/flowcone restart")
            fc_status = {}
            for _ in range(20):
                raw_fc = console.run("ubus call luci.flowcone status 2>/dev/null || true")
                try:
                    fc_status = json.loads(raw_fc)
                    if fc_status.get("running") and fc_status.get("ready4"):
                        break
                except json.JSONDecodeError:
                    pass
                time.sleep(1)
            assert fc_status.get("running") is True and fc_status.get("ready4") is True and fc_status.get("ready6") is False, \
                f"FlowCone 状态异常: {fc_status}"
            fc_log = console.run("logread | grep -i flowcone | tail -n 20")
            assert "ingress attached via TCX" in fc_log and "egress attached via TCX" in fc_log, \
                f"FlowCone 未挂载 eBPF TCX:\n{fc_log}"
            nft_fc = console.run("ls /usr/share/nftables.d/chain-pre/srcnat/10-flowcone.nft 2>/dev/null || true")
            assert "10-flowcone.nft" in nft_fc, "FlowCone fw4 chain-pre 规则未持久化"
            print(f"✓ [6/9] FlowCone 0.2.7 eBPF TCX 挂载与 fw4 持久化通过 (pid={fc_status.get('pid')}, mem={fc_status.get('memory')})")

            # OpenFlow（可选）预置资产（含 3 条自有广告与隐私防护规则）、OpenClash 默认禁用与零 OpenSurge 残留
            expect_openflow = os.environ.get("ENABLE_OPENFLOW", "true").lower() == "true"
            upnp_policy = os.environ.get("UPNP_POLICY", "default_safe").lower()

            os_pkg = console.run("apk list -I 2>/dev/null | grep -i opensurge || true")
            assert not os_pkg.strip(), f"已废弃的 OpenSurge 不得残留:\n{os_pkg}"
            oc_en = console.run("uci -q get openclash.config.enable")
            assert oc_en.strip() == "0", f"OpenClash 应默认禁用，实际: {oc_en}"
            maofan_keep = console.run("test -s /lib/upgrade/keep.d/maofan && echo OK || echo MISS")
            assert maofan_keep.strip() == "OK", "缺少 MaoFan 升级保留清单 /lib/upgrade/keep.d/maofan"

            if expect_openflow:
                expected_assets = [
                    "/usr/sbin/openflowd",
                    "/usr/libexec/openflow/mihomo",
                    "/usr/share/openflow/geodata/geosite.dat",
                    "/usr/share/openflow/geodata/geoip.dat",
                    "/usr/share/openflow/ads/ads-f2a0a82f.mrs",
                    "/usr/share/openflow/ads/ads-ec18d503.mrs",
                    "/usr/share/openflow/ads/Protection-Lists.json",
                    "/lib/upgrade/keep.d/openflow",
                ]
                for asset in expected_assets:
                    chk = console.run(f"test -s '{asset}' && echo OK || echo MISS")
                    assert chk.strip() == "OK", f"OpenFlow 预置资产缺失或为空: {asset}"
                of_svc = console.run("/etc/init.d/openflow enabled && /etc/init.d/openflow running && echo OK || echo FAIL")
                assert of_svc.strip() == "OK", f"OpenFlow 服务未启用或未运行: {of_svc}"
                print("✓ [7/9] OpenFlow（原版 Mihomo + 3 条自有广告防护规则 + keep.d）待命正常，OpenClash 默认禁用，零 OpenSurge")
            else:
                of_pkg = console.run("apk list -I 2>/dev/null | grep -i openflow || true")
                assert not of_pkg.strip(), f"公共版不应安装 OpenFlow:\n{of_pkg}"
                print("✓ [7/9] 公共版零 OpenFlow/OpenSurge 残留，OpenClash 默认禁用")

            # MaoFan 主题 + 屏蔽在线升级 + LED 移除 + 核心服务
            theme = console.run("uci -q get luci.main.mediaurlbase")
            assert theme.strip() == "/luci-static/maofan", f"默认主题非 MaoFan: {theme}"
            mf_upg = json.loads(console.run("ubus call maofan upgrade_start '{\"use_mirror\":true,\"target\":\"all\"}'"))
            assert mf_upg.get("ok") is False, f"MaoFan 在线升级未被拦截: {mf_upg}"
            led_left = console.run("ls /usr/share/luci/menu.d/*led* /www/luci-static/resources/view/system/led.js 2>/dev/null || true")
            assert not led_left.strip(), f"LED 菜单/视图仍有残留:\n{led_left}"
            core_svcs = ["vlmcsd", "nlbwmon", "ttyd", "uhttpd", "dropbear"]
            if upnp_policy != "disabled":
                core_svcs.append("miniupnpd")
            else:
                upnp_en = console.run("uci -q get upnpd.config.enabled || true")
                assert upnp_en.strip() == "0", f"upnp_policy=disabled 时 upnpd 应关闭，实际: {upnp_en}"
            for svc in core_svcs:
                st = console.run(f"/etc/init.d/{svc} enabled && /etc/init.d/{svc} running && echo OK || echo FAIL")
                assert st.strip() == "OK", f"核心服务未启用或未运行: {svc}"
            print(f"✓ [8/9] MaoFan v1.3.2 主题/升级拦截、LED 移除与核心服务运行通过 (upnp={upnp_policy})")

            # LuCI HTTP 端到端登录与路由断言
            console.run("ping -c 1 -W 2 192.168.88.2 >/dev/null 2>&1 || true")
            run_http_checks(http_port, expect_openflow=expect_openflow)
            print(f"✓ [9/9] LuCI HTTP 登录与路由断言全部通过 (openflow={expect_openflow})")
            print("=== ✅ x86-64 QEMU 真核冒烟测试全项通过 ===")
    except Exception:
        if serial_log and serial_log.is_file():
            tail = "\n".join(serial_log.read_text(encoding="utf-8", errors="ignore").splitlines()[-50:])
            print("=== FAIL DUMP: serial.log last 50 lines ===", file=sys.stderr)
            print(tail, file=sys.stderr)
        raise
    finally:
        if console is not None:
            console.close()
        if proc is not None and proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()
        if os.path.exists(sock_path):
            try:
                os.unlink(sock_path)
            except OSError:
                pass


if __name__ == "__main__":
    main()
