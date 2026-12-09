# Cudy TR3600 v1 hardware

Cudy sells this revision as **TR3600 1.0**, a **BE3600 2.5G Wi-Fi 7 Travel
Router**. The dev-kit board code is **R126**. BE3600 is the Wi-Fi speed
class shared by several Cudy models. Match `TR3600 1.0` on the label before
choosing an image. [Cudy product specifications][product] · [Download center][downloads]

| Firmware identifier | Value |
| --- | --- |
| OpenWrt model string | `Cudy TR3600 v1` |
| Board name and DT compatible | `cudy,tr3600-v1` |
| Image profile and sysupgrade CONTROL board | `cudy_tr3600-v1` |
| Additional supported-device metadata | `R126` |
| Build target | `mediatek/filogic`, AArch64 Cortex-A53 |
| Flash layout | Cudy R126 SPI-NAND, UBI dual-slot with shared `rootfs_data` |

## Manufacturer specifications

| Item | TR3600 1.0 |
| --- | --- |
| SoC | MediaTek MT7987B, **2× ARM Cortex-A53**, up to 2.0 GHz |
| RAM | 512 MiB DDR4 (4 Gbit) |
| Flash | 256 MiB SPI-NAND (2 Gbit), 128 KiB erase blocks, 2 KiB pages |
| Ethernet | 2× 2.5 GbE RJ45, one WAN and one LAN |
| 2.4 GHz Wi-Fi | Wi-Fi 7, two spatial streams, up to 688 Mbit/s |
| 5 GHz Wi-Fi | Wi-Fi 7, two spatial streams with 3T3R, up to 2882 Mbit/s |
| Radio and antennas | Two fixed antennas and one internal antenna. Cudy specifies two internal RF front-end paths for 2.4 GHz and three for 5 GHz |
| Wireless capabilities | Cudy lists up to 160 MHz channels, 4096-QAM and MLO. The advertised combined PHY rate is 3570 Mbit/s |
| Interfaces | 1× USB-A 3.0 host, USB-C power input, reset pushbutton, mode switch and system status LED |
| Power | USB-C PD, 9 V ⎓ 2.2 A or 12 V ⎓ 1.6 A. Cudy lists 15 W maximum and 3.9 W idle |
| Enclosure and cooling | 118 × 80 × 27.5 mm, approximately 160 g, internal fan |
| Ambient conditions | Operation 0–40 °C and 10–90% RH. Storage −40–70 °C and 5–95% RH. Humidity ranges are non-condensing |

Wireless rates are advertised PHY rates. Client interoperability, link
rates and MLO in this ImmortalWrt build require measurements on the
router. ESMT `F50L2G41XA` NAND, `M16U4G16256A` DDR4 and `MT7990AN` radio
markings are reported by the upstream submissions. Component substitutions
across units require checking the board. [Cudy datasheet][datasheet] · [OpenWrt #24581][pr24581] · [OpenWrt #25860][pr25860]

## Board wiring in this port

| Signal | Connection and Linux configuration |
| --- | --- |
| CPU and memory | The MT7987B DTS inherits the 500, 1300, 1600 and 2000 MHz operating points and removes `cpu@2` and `cpu@3`. The board DTS declares 512 MiB starting at `0x40000000` |
| WAN | GMAC0 / `eth0`, Realtek RTL8221-family external PHY at Clause 45 MDIO address 1, `2500base-x` to the SoC. GPIO 42 resets the PHY active-low, with 100 ms assert and 120 ms deassert delay |
| LAN | GMAC1 / `eth1`, integrated MediaTek 2.5G PHY at Clause 45 MDIO address 15. LAN also carries failsafe traffic. Live: `eth1` 2500 Mb/s full duplex; `eth0` down until a WAN cable is attached |
| Wi-Fi | PCIe0 with active-high reset on GPIO 38. The live PCI ID is `0x14c3:0x7993` (MT7993) driven by `mt7996e`; `/lib/firmware/mediatek` carries the `mt7990` firmware set. The stock image uses MT7993/MT7976 firmware and `MT7993_MT7976_EEPROM_BE3600_iPAiLNA.bin`; this port reads calibration from `Factory` at `0x1e00`. Driver/firmware load and both bands were verified live; RF accuracy/throughput still need measurement |
| Calibration and MAC addresses | Wi-Fi EEPROM is `0x1e00` bytes at the start of `Factory`. The six-byte MAC base is at `bdinfo` offset `0xde00`. LAN and 2.4 GHz use base + 0, WAN base + 1, 5 GHz base + 2 |
| USB-A host | The DTS enables the MediaTek xHCI host and the USB 3.0 PHY. The image now includes `kmod-usb-storage`, `kmod-usb-storage-uas`, vfat/exfat/ntfs3 and `block-mount`; live root hubs `usb1`/`usb2` are present |
| Status LEDs | GPIO 48 is blue and GPIO 46 is white in the default kernel DTB of the Cudy intermediate image. Both are active-low. This port uses white for boot and blue for running, failsafe and upgrade; live `/sys/class/leds` exposes `blue:status` and `white:status`, matching `01_leds` |
| Reset and mode | GPIO 1 (`KEY_RESTART`, OpenWrt `reset`) and GPIO 0 (OpenWrt `BTN_0`). Both are active-low and polled every 20 ms. A custom action for the mode switch is outside the default image |
| UART | UART0, `ttyS0`, 115200 8N1. Header pinout and I/O voltage require board confirmation |
| Fan | SoC PWM0, `pwm0` pinmux (PIN13), 50 µs period (20 kHz). Active-high GPIO 6 controls the 3.3 V supply (`fan_3p3v` regulator here). Linux exposes PWM duty as the hwmon `pwm1` attribute. The stock firmware drives PWM0 with `cooling-levels = <0 128 255>` and the `fand` daemon |

GPIO assignments and board defaults come from the [board DTS][board-dts],
[Cudy R126 development DTS][r126] and the board DTB selected by the [Cudy intermediate image][reference].

### Comparing the Cudy image with the board DTS

The `260715` intermediate image contains several DTBs. Its board DTB
selects PWM1, while the vendor R126 source and the full stock firmware
use PWM0; the official `fand` and `cooling-levels = <0 128 255>` are the
authority for the fan behavior. This port now follows the stock PWM0
three-level `fand` model; the earlier PWM1/step_wise port was wrong.
The intermediate board DTB reports a 256 MiB default memory node; Cudy
rates the device at 512 MiB and this port declares that size. Usable RAM
after boot must be verified on the router.

The extracted `fdt-1` SHA-256 is
`f41d14bb5544dc114e6e30906366ce08c462b4dbdb5760ba562f93902196d743`.
The intermediate image SHA-256 and source are recorded with the
[vendor reference package][reference].

## Flash, slots and environment

The physical NAND has 256 MiB. The R126 MTD table describes 240 MiB and
assigns 232.25 MiB (`0xe840000`) to `ubi`. UBI holds `kernel` and `rootfs`
for slot 0, `kernel2` and `rootfs2` for slot 1, plus the shared
`rootfs_data` and `u-boot-env`. The vendor sample reports 124 KiB per UBI
logical eraseblock, about 29.5 MiB per rootfs and 140.1 MiB of shared
overlay. The slot sizes and available eraseblocks can change after
upgrades. [Partition table and volume sizes](architecture.md#flash-layout)

The environment configuration in the vendor sample is
`/dev/ubi0_0 0 0x80000 0x80000 1`. The upgrade code resolves the volume by
name. The physical NAND size, UBI partition size and live free LEB count
answer different capacity questions. [Vendor UBI sample][ubi-sample]

## Fan curve and thermal limits

The stock firmware uses a two-step `fand` daemon on `cooling_device0`;
the DTS exposes three PWM levels `<0 128 255>`:

| Cooling state | PWM | Fan trip | Hysteresis |
| --- | ---: | ---: | ---: |
| 0 | 0/255 (off) | — | — |
| 1 | 128/255 (about 50%) | 70 °C | 15 °C |
| 2 | 255/255 (100%) | 95 °C | 15 °C |

`fand` sets the thermal policy to `user_space` and polls every 5 s;
it drops state 1 below 55 °C and state 2 below 80 °C. The active CPU
frequency trip remains at 117 °C; the SoC has hot and critical trips at
120 °C and 125 °C. This port exposes PWM duty and cooling state, with no
tachometer input. [Board DTS][board-dts] · [MT7987 thermal zone][soc-dts]

## Checking the router

Run these read-only commands after booting the target image. Record the
image SHA-256 and source commit with the results.

```sh
cat /tmp/sysinfo/model /tmp/sysinfo/board_name
cat /sys/devices/system/cpu/online
sed -n '1p' /proc/meminfo
cat /proc/mtd
ubinfo -a
fw_printenv dual_boot.current_slot dual_boot.slot_0_invalid dual_boot.slot_1_invalid
iw phy
dmesg | grep -Ei 'spi.nand|rtl822|mt7996|mt7990|xhci|pwm.fan'
```

The board DTS and compiled images can establish configuration. Physical
LED colors, PHY negotiation, USB SuperSpeed, wireless association, the
fan response and bootloader recovery still require device tests.
[Hardware acceptance checklist](verification.md#hardware-level-requires-the-router)

[product]: https://www.cudy.com/products/tr3600-1-0
[datasheet]: https://www.cudy.com/cdn/shop/files/TR3600_Datasheet.pdf?v=14830037411499888383
[downloads]: https://www.cudy.com/zh-cn/pages/download-center/tr3600-1-0
[pr24581]: https://github.com/openwrt/openwrt/pull/24581
[pr25860]: https://github.com/openwrt/openwrt/pull/25860
[board-dts]: ../source/target/linux/mediatek/dts/mt7987b-cudy-tr3600-v1.dts
[soc-dts]: ../source/target/linux/mediatek/dts/mt7987.dtsi
[r126]: ../vendor/Develop_files_for_TR3600/TR3600v1_dts/R126.dts
[reference]: ../vendor/README.md
[ubi-sample]: ../vendor/Develop_files_for_TR3600/readme.txt
