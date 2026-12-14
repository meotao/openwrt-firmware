#!/usr/bin/env python3
"""
[INPUT]: 接收单个参数 <openwrt_dir>，读取 target/linux/mediatek/ 下的 filogic.mk、02_network、11-mt76-caldata 与 platform.sh
[OUTPUT]: 向官方 ImmortalWrt 25.12.2 注入适配 hanwckf/Kwrt 7 分区不死 U-Boot 的 cmcc_rax3000m-emmc 机型定义、独立 DTS 与 sysupgrade.bin 升级逻辑
[POS]: scripts/ 的 CMCC RAX3000M eMMC (.bin) 机型注入器，由 scripts/patch-feeds.sh 调用
[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
"""

import sys
from pathlib import Path

RAX3000M_EMMC_DTS = """// SPDX-License-Identifier: GPL-2.0-or-later OR MIT

/dts-v1/;
#include "mt7981b-cmcc-rax3000m.dts"

/ {
\tmodel = "CMCC RAX3000M (eMMC version)";
\tcompatible = "cmcc,rax3000m-emmc", "mediatek,mt7981";
};

&chosen {
\t/delete-property/ bootargs-override;
\tbootargs = "root=PARTLABEL=rootfs rootwait";
};

&gmac0 {
\tnvmem-cells = <&macaddr_factory_2a 0>;
\tnvmem-cell-names = "mac-address";
};

&gmac1 {
\tnvmem-cells = <&macaddr_factory_24 0>;
\tnvmem-cell-names = "mac-address";
};

&mmc0 {
\t#address-cells = <1>;
\t#size-cells = <0>;
\tbus-width = <8>;
\tmax-frequency = <26000000>;
\tno-sd;
\tno-sdio;
\tnon-removable;
\tpinctrl-names = "default", "state_uhs";
\tpinctrl-0 = <&mmc0_pins_default>;
\tpinctrl-1 = <&mmc0_pins_uhs>;
\tvmmc-supply = <&reg_3p3v>;
\tstatus = "okay";

\tcard@0 {
\t\tcompatible = "mmc-card";
\t\treg = <0>;

\t\tblock {
\t\t\tcompatible = "block-device";

\t\t\tpartitions {
\t\t\t\tblock-partition-factory {
\t\t\t\t\tpartname = "factory";

\t\t\t\t\tnvmem-layout {
\t\t\t\t\t\tcompatible = "fixed-layout";
\t\t\t\t\t\t#address-cells = <1>;
\t\t\t\t\t\t#size-cells = <1>;

\t\t\t\t\t\teeprom_factory_0: eeprom@0 {
\t\t\t\t\t\t\treg = <0x0 0x1000>;
\t\t\t\t\t\t};

\t\t\t\t\t\tmacaddr_factory_a: macaddr@a {
\t\t\t\t\t\t\tcompatible = "mac-base";
\t\t\t\t\t\t\treg = <0xa 0x6>;
\t\t\t\t\t\t\t#nvmem-cell-cells = <1>;
\t\t\t\t\t\t};

\t\t\t\t\t\tmacaddr_factory_24: macaddr@24 {
\t\t\t\t\t\t\tcompatible = "mac-base";
\t\t\t\t\t\t\treg = <0x24 0x6>;
\t\t\t\t\t\t\t#nvmem-cell-cells = <1>;
\t\t\t\t\t\t};

\t\t\t\t\t\tmacaddr_factory_2a: macaddr@2a {
\t\t\t\t\t\t\tcompatible = "mac-base";
\t\t\t\t\t\t\treg = <0x2a 0x6>;
\t\t\t\t\t\t\t#nvmem-cell-cells = <1>;
\t\t\t\t\t\t};
\t\t\t\t\t};
\t\t\t\t};
\t\t\t};
\t\t};
\t};
};

&pio {
\tmmc0_pins_default: mmc0-pins {
\t\tmux {
\t\t\tfunction = "flash";
\t\t\tgroups = "emmc_45";
\t\t};
\t};

\tmmc0_pins_uhs: mmc0-uhs-pins {
\t\tmux {
\t\t\tfunction = "flash";
\t\t\tgroups = "emmc_45";
\t\t};
\t};
};

&wifi {
\t#address-cells = <1>;
\t#size-cells = <0>;
\tnvmem-cells = <&eeprom_factory_0>;
\tnvmem-cell-names = "eeprom";

\tband@1 {
\t\treg = <1>;
\t\tnvmem-cells = <&macaddr_factory_a 0>;
\t\tnvmem-cell-names = "mac-address";
\t};
};
"""

FILOGIC_MK_ANCHOR = "TARGET_DEVICES += cmcc_rax3000m\n"
FILOGIC_MK_BLOCK = """TARGET_DEVICES += cmcc_rax3000m

define Device/cmcc_rax3000m-emmc
  DEVICE_VENDOR := CMCC
  DEVICE_MODEL := RAX3000M eMMC
  DEVICE_VARIANT := (custom U-Boot layout)
  DEVICE_DTS := mt7981b-cmcc-rax3000m-emmc
  DEVICE_DTS_DIR := ../dts
  DEVICE_PACKAGES := kmod-mt7915e kmod-mt7981-firmware mt7981-wo-firmware kmod-usb3 \\
\tautomount e2fsprogs f2fsck mkf2fs losetup kmod-fs-f2fs kmod-mmc
  KERNEL := kernel-bin | lzma | fit lzma $$(KDIR)/image-$$(firstword $$(DEVICE_DTS)).dtb
  KERNEL_INITRAMFS := kernel-bin | lzma | \\
\tfit lzma $$(KDIR)/image-$$(firstword $$(DEVICE_DTS)).dtb with-initrd | pad-to 64k
  IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata
endef
TARGET_DEVICES += cmcc_rax3000m-emmc
"""

NETWORK_ANCHOR = "\tcmcc,rax3000m|\\\n"
NETWORK_REPLACE = "\tcmcc,rax3000m|\\\n\tcmcc,rax3000m-emmc|\\\n"

CALDATA_ANCHOR = """\ttplink,fr365-v1)
\t\tln -sf /tmp/wlan/radio /lib/firmware/$FIRMWARE
\t\t;;"""
CALDATA_REPLACE = """\ttplink,fr365-v1)
\t\tln -sf /tmp/wlan/radio /lib/firmware/$FIRMWARE
\t\t;;
\tcmcc,rax3000m-emmc)
\t\tcaldata_extract_mmc "factory" 0x0 0x1000
\t\t;;"""

PLATFORM_UPGRADE_ANCHOR = """\tairpi,ap3000m|\\
\tarcadyan,mozart|\\
\tglinet,gl-mt2500|\\"""
PLATFORM_UPGRADE_REPLACE = """\tairpi,ap3000m|\\
\tarcadyan,mozart|\\
\tcmcc,rax3000m-emmc|\\
\tglinet,gl-mt2500|\\"""

PLATFORM_COPY_ANCHOR = """platform_copy_config() {
\tcase "$(board_name)" in
\tacer,predator-w6|\\
\tacer,predator-w6d|\\
\tacer,vero-w6m|\\
\tairpi,ap3000m|\\
\tarcadyan,mozart|\\
\tglinet,gl-mt2500|\\"""
PLATFORM_COPY_REPLACE = """platform_copy_config() {
\tcase "$(board_name)" in
\tacer,predator-w6|\\
\tacer,predator-w6d|\\
\tacer,vero-w6m|\\
\tairpi,ap3000m|\\
\tarcadyan,mozart|\\
\tcmcc,rax3000m-emmc|\\
\tglinet,gl-mt2500|\\"""


def patch_once(path: Path, anchor: str, replacement: str, marker: str) -> None:
    if not path.is_file():
        raise SystemExit(f"ERROR: 缺少目标文件 {path}")
    text = path.read_text(encoding="utf-8")
    if marker in text:
        print(f"  [skip] already patched: {path}")
        return
    if anchor not in text:
        raise SystemExit(f"ERROR: {path} 未命中预期锚点，拒绝静默跳过")
    path.write_text(text.replace(anchor, replacement, 1), encoding="utf-8")
    print(f"  [ok] patched: {path}")


def main() -> None:
    if len(sys.argv) != 2:
        print("Usage: patch-rax3000m-emmc.py <openwrt_dir>", file=sys.stderr)
        sys.exit(1)

    owrt = Path(sys.argv[1])
    mtk = owrt / "target/linux/mediatek"
    if not mtk.is_dir():
        raise SystemExit(f"ERROR: 未找到 {mtk}")

    dts_path = mtk / "dts/mt7981b-cmcc-rax3000m-emmc.dts"
    dts_path.write_text(RAX3000M_EMMC_DTS, encoding="utf-8")
    print(f"  [ok] wrote DTS: {dts_path}")

    patch_once(
        mtk / "image/filogic.mk",
        FILOGIC_MK_ANCHOR,
        FILOGIC_MK_BLOCK,
        "define Device/cmcc_rax3000m-emmc",
    )
    patch_once(
        mtk / "filogic/base-files/etc/board.d/02_network",
        NETWORK_ANCHOR,
        NETWORK_REPLACE,
        "\tcmcc,rax3000m-emmc|\\",
    )
    patch_once(
        mtk / "filogic/base-files/etc/hotplug.d/firmware/11-mt76-caldata",
        CALDATA_ANCHOR,
        CALDATA_REPLACE,
        "\tcmcc,rax3000m-emmc)",
    )

    platform_sh = mtk / "filogic/base-files/lib/upgrade/platform.sh"
    if not platform_sh.is_file():
        raise SystemExit(f"ERROR: 缺少 {platform_sh}")
    ptxt = platform_sh.read_text(encoding="utf-8")
    changed = False
    if PLATFORM_UPGRADE_REPLACE not in ptxt:
        if PLATFORM_UPGRADE_ANCHOR not in ptxt:
            raise SystemExit(f"ERROR: {platform_sh} 未命中 platform_do_upgrade eMMC 锚点")
        ptxt = ptxt.replace(PLATFORM_UPGRADE_ANCHOR, PLATFORM_UPGRADE_REPLACE, 1)
        changed = True
    if PLATFORM_COPY_REPLACE not in ptxt:
        if PLATFORM_COPY_ANCHOR not in ptxt:
            raise SystemExit(f"ERROR: {platform_sh} 未命中 platform_copy_config eMMC 锚点")
        ptxt = ptxt.replace(PLATFORM_COPY_ANCHOR, PLATFORM_COPY_REPLACE, 1)
        changed = True
    if changed:
        platform_sh.write_text(ptxt, encoding="utf-8")
        print(f"  [ok] patched: {platform_sh}")
    else:
        print(f"  [skip] already patched: {platform_sh}")

    print("✓ cmcc_rax3000m-emmc (hanwckf/Kwrt 7 分区 sysupgrade.bin) 机型注入完成")


if __name__ == "__main__":
    main()
