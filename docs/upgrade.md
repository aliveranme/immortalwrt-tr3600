# Flashing, upgrades and recovery

## Artifacts

| File | What it is |
| --- | --- |
| `openwrt-mediatek-filogic-cudy_tr3600-v1-squashfs-sysupgrade.bin` | OpenWrt sysupgrade tar: FIT kernel, squashfs root, metadata |
| `openwrt-mediatek-filogic-cudy_tr3600-v1-ram-recovery.itb` | FIT image with kernel, DTB and initramfs for RAM boot |
| `openwrt-mediatek-filogic-cudy_tr3600-v1-initramfs-kernel.bin` | same contents as the RAM FIT |
| `*.manifest` | package list of the image |
| `sha256sums` | checksums for the files above |

The sysupgrade image does **not** contain BL2 or U-Boot and is not written
by the Cudy TFTP recovery tool.

## First installation from Cudy stock firmware

From the Cudy web interface for **TR3600 1.0**, upload Cudy's
`cudy_tr3600-v1-sysupgrade_260715.bin` and wait for the intermediate OpenWrt
firmware to boot. Then use OpenWrt sysupgrade with this project's image.
Keep the matching Cudy stock recovery file available. This installation
sequence is described in the upstream submission and remains a hardware
acceptance item for this port. [Vendor reference](../vendor/README.md) · [OpenWrt submission](https://github.com/openwrt/openwrt/pull/24581)

Check the board name, slots and volumes on the intermediate firmware
before proceeding.

```sh
cat /tmp/sysinfo/board_name          # cudy,tr3600-v1
cat /proc/mtd
ubinfo -a
fw_printenv dual_boot.current_slot dual_boot.slot_0_invalid dual_boot.slot_1_invalid
```

## sysupgrade

Copy the sysupgrade image to the router and proceed only if the image
test passes. `sysupgrade -T` checks the image. The actual upgrade checks
the attached volumes, boot parameters and live UBI capacity.

```sh
sysupgrade -T /tmp/openwrt-...-sysupgrade.bin &&
    sysupgrade /tmp/openwrt-...-sysupgrade.bin
```

The configuration in `/etc/config` is preserved by default; the fan
configuration is explicitly kept by
`/lib/upgrade/keep.d/fan`. `sysupgrade -n` discards the
configuration.

The write targets the **inactive** kernel and rootfs. The procedure also
updates the shared overlay marker and U-Boot environment. Keep power
connected throughout the upgrade.

## What the upgrade does

```mermaid
flowchart TD
    A[Check image tar and CONTROL board] --> B[Validate boot parameters and U-Boot environment]
    B --> C[Check live UBI capacity]
    C --> D[Mark destination slot invalid]
    D --> E[Remove target ubiblocks and resize as needed]
    E --> F[Write rootfs and verify read-back hash]
    F --> G[Write kernel and verify read-back hash]
    G --> H[Stage configuration or reset marker in rootfs_data]
    H --> I[Mark destination valid and set it as current slot]
    I --> J[Reboot]
```

- The destination slot is `upgrade_image_slot` from U-Boot, e.g. 0 -> 1
  writes `kernel2`/`rootfs2`.
- The script cross-checks `current_slot`, `boot_*_part`,
  `upgrade_*_part`, `env_part` and `rootfs_data_part`; an inconsistent
  state aborts before any write.
- Free space is checked with `avail_eraseblocks` and the target volume
  `reserved_ebs`. If one volume must grow more than the current free
  LEBs, the other target volume is shrunk first.
- The destination `slot_X_invalid` is set to 1 **before** any volume is
  touched. U-Boot must not select a half-written slot.
- Both volume writes are followed by a SHA-256 read-back.
- The configuration marker is written to the shared `rootfs_data` and
  synced before the environment switch.
- The final `fw_setenv` requests `slot_X_invalid=0` and `current_slot=X`
  in a single environment update.

## Power loss and rollback

Once the invalid flag is persisted, an interruption during a kernel or
rootfs write leaves the old slot selected in the environment. Behavior
during either environment write remains unverified for this U-Boot build.
Fallback depends on the failure U-Boot detects and the other slot being
valid. The firmware has no userspace boot-success watchdog for automatic
rollback after a late kernel or service failure.

The shared overlay records its owner. When either slot boots with an
overlay owned by the other slot, the preinit hook asks fstools to reset
it. Configuration from the previous boot may be lost during this reset.

## Verifying the active slot

```sh
fw_printenv dual_boot.current_slot dual_boot.slot_0_invalid dual_boot.slot_1_invalid
cat /sys/module/boot_param/parameters/boot_image_slot
cat /sys/module/boot_param/parameters/upgrade_image_slot
ubinfo -a
```

Volume names must be `kernel`/`rootfs` for slot 0 and `kernel2`/`rootfs2`
for slot 1. The active rootfs is on a `ubiblock` device.

## Recovery

1. **U-Boot fallback** can select the other valid slot for boot failures
   it detects. Record which failure modes trigger it on the router.
2. **RAM boot** uses `*-ram-recovery.itb` with a compatible U-Boot. Use the
   resulting shell for inspection. This path still needs verification on
   Cudy's shipped bootloader.
3. **Vendor TFTP recovery** uses the matching TR3600 1.0 stock firmware
   according to Cudy's instructions. [Cudy recovery guide](https://www.cudy.com/en-us/blogs/faq/how-to-recovery-the-cudy-router-from-openwrt-firmware-to-cudy-official-firmware)
4. **Serial console** uses UART0 at 115200 8N1. Record the boot log when
   testing with a confirmed header pinout and voltage.

Do not write individual kernel/rootfs volumes by hand or reformat the
whole UBI device unless you have a verified backup and console access.

## Fan settings

The fan defaults are kept in `/etc/config/fan`:

```sh
uci set fan.info.low_speed_temp='70'
uci set fan.info.high_speed_temp='95'
uci set fan.info.hysteresis='15'
uci commit fan
service fan restart
```

Use ascending whole temperatures from 30 to 110 °C. The `fand` daemon
owns `cooling_device0`, sets `user_space`, and applies the three DTS
levels `<0 128 255>`; it drops state 1 below 55 °C and state 2 below
80 °C. CPU throttling retains its own 117 °C trip. `enabled=0` forces
state 0. [Fan curve and hysteresis](hardware.md#fan-curve-and-thermal-limits)

## Post-flash checklist

1. Check the board name, CPU count, available RAM, kernel version and active slot.
2. Check both kernel/rootfs pairs, `rootfs_data` and `u-boot-env` with `ubinfo -a`.
3. Check 2.5 GbE negotiation on LAN (`eth1`) and WAN (`eth0`), the button events and a USB 3.0 device.
4. Associate a client on each Wi-Fi band and record rates and stability.
5. Measure fan duty and cooling state across the temperature thresholds and after cooling.
6. Verify upgrades in both directions and record which slot boots after interrupted volume and environment writes.
7. Record the image SHA-256 and serial log with each result.
