# Cudy TR3600 reference package

This directory keeps Cudy's "Develop files for TR3600" package, unmodified,
as the hardware reference for this port. It is **not** a build input and is
not installed into the firmware.

## Provenance

- Package: Cudy `Develop_files_for_TR3600` (TR3600 v1, board `R126`).
- Intermediate firmware: Cudy `cudy_tr3600-v1-sysupgrade_260715.bin`
  (13.5 MiB), the vendor image used to move between Cudy stock firmware and
  a third-party image.
- Keep the files byte-identical to the vendor package when updating this
  directory.

## Contents

| Path | Purpose | SHA-256 |
| --- | --- | --- |
| `Intermediate firmware/cudy_tr3600-v1-sysupgrade_260715.bin` | Vendor intermediate image | `ba259ec55c3bd8fcd4b34660e629ad9542c815ed2bb4ec57bef8ff977771df90` |
| `TR3600v1_dts/R126.dts` | Vendor board DTS | `fd6e5d9b8b5733abdb312f461d34c22b9e121e9f76a7c6c61b9bcd682c95246a` |
| `TR3600v1_dts/mt7987.dtsi` | Vendor SoC dtsi | `f04c9bdc1ff304961ef4c4a24871455fa56ba1e2eea62688d827289dcd5dc711` |
| `TR3600v1_dts/mt7987a.dtsi` | Vendor SoC dtsi | `dde0ddef68a345b1e48174835a291242f7f78c2a49135efc2f859fd1e555d528` |
| `TR3600v1_dts/mt7987b.dtsi` | Vendor SoC dtsi | `36c7e7fa508bb13ffd047754b89730621efda4b27178c7805541676ba4786e96` |
| `TR3600v1_dts/mt7987-netsys-gmac1-e2p5g-rtl8221.dtsi` | RTL8221 2.5G PHY wiring | `5382d32b06e1cb9d2cc839780046afa368374b7dd9ce9204e6a2db743b529f95` |
| `TR3600v1_dts/mt7987-netsys-gmac12.dtsi` | Two-GMAC configuration | `682cb74eca1e0d585f64e3c6905d23c979aaec9d7cfbce82cd5c4d326039f53d` |
| `TR3600v1_dts/mt7987-netsys-gmac123.dtsi` | MediaTek GMAC/switch reference | `3fab22235aa88a5619ebad60b357c05d9dd36d5e91b68f649b962f7bedd80be9` |
| `TR3600v1_dts/mt7987-pinctrl.dtsi` | Vendor pinctrl | `14679e6f2f50755b25c7d6212f7b5687cece12e9f1dc3746521e0758d02cd266` |
| `TR3600v1_dts/mt7987-spim-nand.dtsi` | Vendor SPI-NAND | `c040392f85b9e2ff6b7e379c286589f92b362142c7d19f730881252fcf436ed2` |
| `999-ubi-add-configurable-rootdev.patch` | Vendor dual-slot kernel change | `b5afa74d34ff2786aec41127363f539b036eef20192ee002555a9cdc53713665` |
| `readme.txt` | Vendor dual-image notes | `a4d745fa9d9ad5beaa2ee40bcbf057ef0f3b5ff91408fe7f9fadc8c6b40e6eb7` |

`TR3600v1_dts/readme.txt` also belongs to the vendor package
(`ff906f82fd40b88a5b4fa60547daed97c964ff4d5402211a8fca5c0acac8604d`).

## How this repository uses it

- The board DTS under `source/target/linux/mediatek/dts/` starts from
  `R126.dts` but uses upstream bindings: `nvmem-cells`/`mac-base` instead of
  `mtd-mac-address`, a read-only `Factory`/`bdinfo`, an EEPROM nvmem cell,
  upstream thermal trips and the `tr3600-fan` service.
- `999-ubi-add-configurable-rootdev.patch` is already applied in the
  `source/` fork; the vendor copy is kept for provenance and review.
- The intermediate firmware is **not** built or repackaged by this project.
  It is kept so the recovery procedure can be reproduced without hunting for
  the vendor file.

## First installation and recovery

Use Cudy's intermediate-firmware/TFTP procedure for the first move off the
stock firmware. The intermediate image is for the vendor web/TFTP recovery
path; it is not this project's sysupgrade image and must not be renamed or
flashed as one. The repository's RAM recovery FIT is separate and is only
booted from a compatible U-Boot.

## Licensing

The vendor DTS and patch files carry their own GPL-2.0/MIT notices. The
intermediate firmware is Cudy's proprietary image, redistributed here
unmodified for recovery reference only; it is not covered by this
repository's GPL-2.0 license.
