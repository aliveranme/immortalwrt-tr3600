# Firmware architecture

This guide describes the TR3600 v1 boot chain, flash layout, network
mapping and thermal control. [Device model and hardware specifications](hardware.md)

## Flash layout

The vendor MTD table describes 240 MiB of the 256 MiB SPI NAND. The
remaining 16 MiB lie outside the named partitions in this table.

| MTD | Offset | Size | Name | Notes |
| --- | --- | --- | --- | --- |
| mtd0 | `0x0` | `0x10000000` (256 MiB) | `spi0.0` | whole chip |
| mtd1 | `0x0` | `0x100000` (1 MiB) | `BL2` | read-only boot loader |
| mtd2 | `0x100000` | `0x80000` (512 KiB) | `backup` | writable vendor data |
| mtd3 | `0x180000` | `0x400000` (4 MiB) | `Factory` | read-only, Wi-Fi EEPROM |
| mtd4 | `0x580000` | `0x40000` (256 KiB) | `bdinfo` | read-only, MAC base at `0xde00` |
| mtd5 | `0x5c0000` | `0x200000` (2 MiB) | `FIP` | read-only, U-Boot |
| mtd6 | `0x7c0000` | `0xe840000` (232.25 MiB) | `ubi` | dual-slot firmware + data |

`IMAGE_SIZE := 237824k` in the device rule equals the `ubi` partition size.

## UBI layout

The vendor `ubinfo -a` sample reports 124 KiB per LEB, 1858 LEBs total,
38 reserved physical eraseblocks and 101 free LEBs. These volume IDs are
from that sample. The firmware locates the environment volume by name.

| Volume | ID | LEBs | Size | Purpose |
| --- | --- | --- | --- | --- |
| `u-boot-env` | 0 | 9 | 1.09 MiB | dual-slot state, `fw_env.config` uses 512 KiB |
| `kernel` | 1 | 30 | 3.63 MiB | slot 0 FIT kernel |
| `kernel2` | 2 | 30 | 3.63 MiB | slot 1 FIT kernel |
| `rootfs` | 3 | 244 | 29.55 MiB | slot 0 squashfs |
| `rootfs2` | 4 | 245 | 29.67 MiB | slot 1 squashfs |
| `rootfs_data` | 5 | 1157 | 140.1 MiB | shared overlay and configuration |

When UBI space is tight, the upgrade may shrink one volume of the
inactive slot before growing the other volume of that same slot.
`rootfs_data` stays shared. First boot can reset its overlay contents
according to the slot marker and ownership checks below.

## Boot chain

```
BL2 -> FIP (U-Boot) -> FIT kernel from kernel/kernel2
    -> squashfs from rootfs/rootfs2 (ubiblock)
    -> overlayfs over the shared rootfs_data
```

U-Boot passes the active slot and the target volume names on the kernel
command line, for example:

```
ubi.rootfs_volume=rootfs2
boot_param.boot_kernel_part=kernel2
boot_param.boot_rootfs_part=rootfs2
boot_param.upgrade_kernel_part=kernel
boot_param.upgrade_rootfs_part=rootfs
boot_param.env_part=u-boot-env
boot_param.rootfs_data_part=rootfs_data
boot_param.dual_boot
boot_param.boot_image_slot=1
boot_param.upgrade_image_slot=0
```

`kernel/boot_param.c` and the UBI `rootfs_volume` change come from the
vendor patch `999-ubi-add-configurable-rootdev.patch`, applied in the
`source/` fork. The kernel exposes the values under
`/sys/module/boot_param/parameters/`.

## Dual-slot state

The U-Boot environment records the selected slot and validity flags.

- `dual_boot.current_slot`: 0 or 1.
- `dual_boot.slot_0_invalid`, `dual_boot.slot_1_invalid`: 1 means the slot
  must not be selected.

The upgrade script persists the destination invalid flag before writing
its volumes. It requests the slot switch after both volume writes pass
read-back verification. Power-loss behavior also depends on U-Boot's
environment recovery. [Upgrade and rollback procedure](upgrade.md)

## Shared overlay ownership

`rootfs_data` is one UBIFS volume shared by both slots. It contains the
usual `upper/` and `work/` directories plus:

- `.tr3600-slot-0` / `.tr3600-slot-1`: pending configuration marker for a
  slot. A non-empty marker is the staged `sysupgrade.tgz`; an empty marker
  means "reset configuration on this slot's first boot".
- `.tr3600-owner` (inside `upper/`): the slot that initialized the current
  overlay.
- `.fs_state`: fstools state. The preinit hook sets it to `1` (pending)
  when it wants fstools to reset the overlay while keeping the staged
  configuration archive.

At early preinit (`79_cudy_tr3600_overlay`) the board mounts the volume,
checks the marker for the booting slot and the owner of the overlay, and
either restores, clears or preserves the staged backup. It then asks
fstools to reset the overlay if the state is inconsistent. After
`mount_root`, `81_cudy_tr3600_owner` records the slot that actually owns a
writable overlay; a rollback to the other slot therefore discards the
foreign configuration instead of mounting it with the wrong rootfs.

If the overlay cannot be prepared, or `mount_root` falls back to a RAM
overlay, the hooks enter failsafe. With failsafe disabled they stop in
preinit instead of booting with ambiguous state.

## Fan and thermal control

PWM channel 1 runs at 20 kHz and GPIO 6 enables the 3.3 V regulator. The
firmware exposes PWM duty and cooling state.

Upstream `mt7987.dtsi` defines four active trips:

| Trip | Default | Cooling map |
| --- | --- | --- |
| `active-hot` | 117 °C | CPU frequency scaling |
| `active-high` | 85 °C | fan level 3 (100%) |
| `active-med` | 70 °C | fan level 2 (75%) |
| `active-low` | 55 °C | fan level 1 (50%) |

The board DTS overrides the three fan trips. The service validates the
complete configuration before writing any threshold and selects trips
through their `pwm-fan` cooling bindings. `enabled=0` skips runtime
overrides. Reboot with overrides disabled to restore the DTS defaults.
`/lib/upgrade/keep.d/tr3600-fan` preserves the configuration on sysupgrade.

The kernel `step_wise` governor does not necessarily return the fan to
level 0 after the router cools down; a low duty cycle after cooling is
expected.

## Network

| GMAC | PHY | Role | MAC |
| --- | --- | --- | --- |
| `gmac0` | RTL8221B, C45 address 1, reset GPIO 42 | WAN (`eth0`) | bdinfo `0xde00` + 1 |
| `gmac1` | internal 2.5G PHY, C45 address 15 | LAN (`eth1`) | bdinfo `0xde00` |

`02_network` maps `eth1` to LAN and `eth0` to WAN for
`cudy,tr3600-v1`; `05_set_preinit_iface` brings up `eth1` for failsafe.
The WAN PHY is probed through Clause 45 MDIO as in the Cudy kernel DTB.
The active-low reset uses 100 ms assertion and 120 ms deassertion delay.

## Wi-Fi

The MT7990 radio is on PCIe0. The board resets it with GPIO 38 (active
high), matching the upstream MT7987 reference boards. Calibration data comes
from the read-only `Factory` partition at offset 0 (`0x1e00` bytes).
The 2.4 GHz band shares the LAN/base MAC; the 5 GHz band uses base + 2.
Both bands use `kmod-mt7996e` and the MT7990 firmware.

## Images

| Artifact | Contents | Use |
| --- | --- | --- |
| `*-squashfs-sysupgrade.bin` | tar with FIT `kernel`, squashfs `root`, metadata | sysupgrade |
| `*-ram-recovery.itb` | same initramfs kernel as `*-initramfs-kernel.bin` | boot from a compatible U-Boot |
| `*.manifest` | installed package list | verification |
| `sha256sums` | artifact checksums | verification |

The sysupgrade image does not contain the U-Boot or BL2. It is written to
the UBI volumes by the running firmware, not by TFTP.
