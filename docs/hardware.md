# TR3600 v1 hardware facts

Source: Cudy's `Develop_files_for_TR3600` package and live-device checks.

- SoC: MediaTek MT7987B, 4x Cortex-A53, 512 MiB DDR4.
- Flash: SPI NAND, 128 KiB erase blocks, 2 KiB pages.
- MTD layout: `BL2`, `backup`, `Factory`, `bdinfo`, `FIP`, `ubi`.
- UBI volumes: `u-boot-env`, `kernel`, `kernel2`, `rootfs`, `rootfs2`,
  `rootfs_data`.
- The two slots share `rootfs_data`; U-Boot passes the active and upgrade
  slot through `boot_param.*` kernel arguments.
- U-Boot environment: `/dev/ubi0_0`, `0x0`, `0x80000`, `0x80000`, 1 sector.
- Ethernet: two 2.5G ports (GMAC0 via RTL8221, GMAC1 internal PHY).
- Wi-Fi: MT7996E, MT7990 firmware; both bands use one driver.
- Fan: PWM channel 1, 50 µs period (20 kHz), GPIO 6 enables the 3.3 V rail.
- Fan feedback: no tachometer; only PWM duty is readable.
- Fan trips: `active-low`/`active-med`/`active-high` (55/70/85 °C) drive
  PWM levels 1/2/3; the hottest active trip (`active-hot`, 117 °C) stays
  bound to CPU throttling. `tr3600-fan` selects the three coolest active
  trips by temperature, so the mapping does not depend on trip indices.

## Upgrade invariants

1. Never switch `dual_boot.current_slot` before both volumes are written and
   read back successfully.
2. Mark the destination slot invalid before touching either volume.
3. Keep the shared overlay marker and backup archive consistent with the
   slot that is about to boot.
4. Do not assume `rootfs_data` is private to one slot.
5. Do not write a TR3000 or generic MT7987 image to this device.
