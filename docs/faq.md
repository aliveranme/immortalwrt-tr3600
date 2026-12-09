# Frequently asked questions

## What do "small partition" and "large partition" (小分区/大分区) mean?

They are community terms, not OpenWrt or kernel features. They describe
**flash layout variants** for a router:

- A **small partition** build keeps the vendor partition table. Vendor
  partitions (factory data, backups, FIP, dual slots) take their original
  space, so the writable rootfs/overlay is comparatively small.
- A **large partition** build uses a modified partition table and usually
  a modified U-Boot. Space is taken from vendor partitions, or the two
  firmware slots are merged into one, or the `rootfs_data` area is
  enlarged. This gives more room for packages and overlay, but the image
  is only compatible with that modified layout.

Some devices ship both variants as separate images (for example a
`-ubootmod` image for the large layout and a stock image for the small
one). The terms are device-specific: on one router "large" may mean a
bigger `rootfs_data`, on another it may mean a single large rootfs
instead of A/B slots. Never assume a "large partition" image from another
device or another community build fits this router.

### What does it mean for the TR3600?

The Cudy TR3600 v1 uses a **fixed vendor dual-slot layout**:

- MTD `ubi` partition: `0xe840000` = 232.25 MiB.
- UBI LEB size: 126,976 bytes (124 KiB); 1858 LEBs at the factory layout.
- `kernel` / `kernel2`: 30 LEBs each, 3.6 MiB each.
- `rootfs` / `rootfs2`: 244 / 245 LEBs, about 29.5 MiB each.
- `rootfs_data`: 1157 LEBs, about 140.1 MiB, shared by both slots.
- The factory layout leaves about 101 free LEBs (12.2 MiB) for volume
  growth.

So this port is neither a community "small" nor a "large" mod: it uses
the vendor dual-slot table and the full vendor UBI area. The two 29.5 MiB
rootfs slots plus the shared 140 MiB overlay are the design, not a
limitation that `sysupgrade` can change.

A "large partition" TR3600 image would have to change the MTD partitions
or the U-Boot environment and the dual-slot volume names. It is **not**
compatible with this repository's image, and flashing it on the vendor
layout (or the reverse) can leave the router unable to boot. Use only
images built for this repository and its documented layout.

### How do I check the layout?

```sh
cat /proc/mtd
ubinfo -a
fw_printenv dual_boot.current_slot dual_boot.slot_0_invalid dual_boot.slot_1_invalid
```

The `ubi` partition size and the volume names above are the signature of
the supported layout. The sizes can move slightly after upgrades because
`ubirsvol` resizes the inactive slot within the free LEBs, but the names
and the total UBI size stay the same.

## Is this the same as Cudy TR3000?

No. TR3000 is MT7981B with a different flash layout and Wi-Fi. Do not
flash TR3000 images, and do not treat this DTS as a TR3000 variant.

## Why not use the ImmortalWrt ImageBuilder?

The ImageBuilder only assembles images for profiles that already exist in
its profile list. It has no `cudy_tr3600-v1` profile and cannot carry this
board's DTS, kernel patch, dual-slot scripts, preinit hooks or fan
service. The ImageBuilder is useful for package-only customisation after
a board is fully supported upstream; this project needs a full source
build.

## Why is the source a submodule instead of a patch?

A patch applied at build time breaks whenever the upstream context moves.
The device support lives as normal commits on the `tr3600` branch of the
fork; upstream updates are merged there and conflicts are resolved once.
The parent repository pins the exact submodule commit, so a build never
silently follows a moving branch.

## Why are the feeds pinned to commits?

`feeds.conf` uses `^<commit>` for every feed. Branch-based feeds would
change package versions between two builds of the same source commit.
To update a feed, change its commit, run the tests and rebuild.

## Why does the fan stay at the lowest level after cooling?

The kernel `step_wise` governor reduces the cooling state when the
temperature falls, but does not necessarily turn the fan off at the
lowest trip. A low duty cycle after the router cools down is expected.
`enabled=0` leaves the device-tree curve in effect; the PWM value can be
checked in `/sys/class/hwmon/hwmon*/pwm1`.

## Is Wi-Fi verified?

The driver and firmware selection are part of the build and the board
DTS has the PCIe and EEPROM wiring, but both bands still need a hardware
test on a TR3600 v1. The 2.4 GHz band shares the LAN/base MAC by vendor
design; the 5 GHz band uses base + 2. Record the PCIe device, driver and
firmware versions when testing.

## What is the RAM recovery FIT, and is it the Cudy TFTP image?

No. The RAM FIT is an initramfs kernel that runs entirely in RAM from a
compatible U-Boot. Cudy's recovery procedure uses its own intermediate
firmware and TFTP/web tool and writes flash. They are different files and
different procedures.

## How do I restore the stock firmware?

Use Cudy's recovery procedure with the matching TR3600 v1 stock or
intermediate image. Keep the vendor file and a serial console available.
This repository's sysupgrade image is not a stock-restore image.

## The build is slow or a download is stuck

The first build downloads the toolchain and all package sources. Reuse
`source/dl` between builds. `build.sh` retries `make download` with a
timeout; if GitHub is slow, unset a slow HTTP proxy or set
`FEEDS_MIRROR`. The GitHub Actions build has a download cache and does
not use the local network.

## Why does sysupgrade reject my image?

The board check requires `BOARD=cudy_tr3600-v1` and the supported device
IDs `cudy,tr3600-v1`/`R126`; the image must also fit the free UBI
eraseblocks of the inactive slot. An image for another board, another
flash layout, or a build without the dual-slot volumes is rejected before
any write.
