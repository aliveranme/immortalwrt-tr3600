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

The vendor intermediate firmware is kept at
`vendor/Develop_files_for_TR3600/Intermediate firmware/`. Use Cudy's
documented intermediate-firmware/TFTP procedure for the first move off
the stock firmware. That procedure is vendor-specific and has not been
re-verified in this repository.

- Keep the matching Cudy stock firmware and the vendor recovery procedure
  available before starting.
- Do not rename this project's sysupgrade image to the vendor recovery
  name, and do not flash it through the vendor web UI.
- The RAM recovery FIT is for a compatible U-Boot, not for the vendor web
  recovery page.
- After the first OpenWrt boot, verify the board name, slots and volumes
  before the first sysupgrade:

```sh
cat /tmp/sysinfo/board_name          # cudy,tr3600-v1
cat /proc/mtd
ubinfo -a
fw_printenv dual_boot.current_slot dual_boot.slot_0_invalid dual_boot.slot_1_invalid
```

## sysupgrade

Copy the sysupgrade image to the router, test it, then upgrade:

```sh
sysupgrade -T /tmp/openwrt-...-sysupgrade.bin
sysupgrade /tmp/openwrt-...-sysupgrade.bin
```

The configuration in `/etc/config` is preserved by default; the fan
configuration is explicitly kept by
`/lib/upgrade/keep.d/tr3600-fan`. `sysupgrade -n` discards the
configuration.

The image is written to the **inactive** slot; the running slot is not
touched. Do not reboot or remove power during the write/verify phase.

## What the upgrade does

```mermaid
flowchart TD
    A[check image tar and CONTROL board] --> B[read boot_param slots and volume names]
    B --> C[mark destination slot invalid in U-Boot env]
    C --> D[remove target ubiblocks]
    D --> E[ensure target volumes have enough free LEBs]
    E --> F[write rootfs, read back and compare SHA-256]
    F --> G[write kernel, read back and compare SHA-256]
    G --> H[stage sysupgrade.tgz or reset marker in rootfs_data]
    H --> I[set destination invalid=0 and current_slot=destination]
    I --> J[reboot into the new slot]
```

Details:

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
- Only the final `fw_setenv` sets `slot_X_invalid=0` and
  `current_slot=X`; if it fails, the old slot keeps booting.

## Power loss and rollback

If power is lost during the volume write, the destination slot stays
invalid and the current slot is unchanged. If power is lost after the
environment switch, U-Boot may select the new slot; its volumes were
already verified. If the new slot does not boot, the vendor U-Boot's
dual-boot logic falls back to the other valid slot.

On a fallback, the shared overlay belongs to the old slot. The preinit
hook detects the foreign owner, drops the staged configuration and asks
fstools to reset the overlay, so the old rootfs is not mounted with the
other slot's libraries or configuration.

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

1. **Automatic fallback**: U-Boot switches to the other valid slot if the
   selected slot fails. This is the normal recovery path after a failed
   upgrade.
2. **RAM boot**: load `*-ram-recovery.itb` from a compatible U-Boot (TFTP
   or USB) and boot it. It runs entirely in RAM and does not write flash;
   use it to inspect `ubinfo -a`, `fw_printenv` and the volumes.
3. **Vendor TFTP recovery**: use Cudy's recovery procedure and the
   matching vendor intermediate/stock image. This is the path back to the
   stock firmware if both slots are unusable.
4. **Serial console**: the board exposes UART0 at 115200 8N1
   (`console=ttyS0,115200n1`). Keep a log when testing a new build.

Do not write individual kernel/rootfs volumes by hand or reformat the
whole UBI device unless you have a verified backup and console access.

## Fan settings

The fan defaults are kept in `/etc/config/tr3600-fan`:

```sh
uci set tr3600-fan.fan.low='55'
uci set tr3600-fan.fan.med='70'
uci set tr3600-fan.fan.high='85'
uci commit tr3600-fan
service tr3600-fan restart
```

`low < med < high`, all in 30..110 °C. `enabled=0` leaves the device-tree
values. The service writes the three coolest active thermal trips; the
hottest active trip (117 °C) remains assigned to CPU throttling. The
kernel `step_wise` governor may keep the fan at the lowest level after
cooling down.

## Post-flash checklist

1. Board name, kernel version and active slot.
2. `ubinfo -a` shows both kernel/rootfs pairs, `rootfs_data` and
   `u-boot-env`.
3. Both Ethernet ports link at the expected speed; LAN is `eth1`, WAN is
   `eth0`.
4. 2.4 GHz and 5 GHz scan and accept a client.
5. Fan starts at 55 °C, steps at 70/85 °C, and the PWM value matches
   `cat /sys/class/hwmon/hwmon*/pwm1`.
6. A second sysupgrade switches back to the other slot.
7. Power loss during a write leaves the old slot bootable.
8. Record the image SHA-256 and the serial log with each result.
