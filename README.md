# ImmortalWrt for Cudy TR3600 v1 (BE3600)

Reproducible ImmortalWrt firmware for the Cudy TR3600 v1 (`R126`,
MediaTek MT7987B). This repository keeps only the device delta on top of a
pinned ImmortalWrt revision and builds it with GitHub Actions.

The commercial name is "BE3600"; the hardware model is **TR3600 v1**. Do not
confuse it with Cudy TR3000 (MT7981B), which uses a different DSoC, flash
layout and Wi-Fi hardware.

## Current status

Implemented in `patches/device/0001-tr3600-device-support.patch`:

- MT7987B board DTS: CPU, SPI NAND/UBI, dual 2.5G Ethernet, MT7996E Wi-Fi,
  LEDs, buttons, USB 3.0 and PWM fan.
- TR3600 dual-slot layout: `kernel`/`kernel2`, `rootfs`/`rootfs2`,
  shared `rootfs_data`, U-Boot environment in UBI.
- Dual-slot upgrade script with free-LEB checks, read-back verification,
  configuration staging and invalidation before switching slots.
- Shared overlay ownership checks when the bootloader falls back to the
  other slot.
- Fan control: four PWM levels `0/128/192/255` (off/50%/75%/100%) and
  active trips at 55/70/85 °C.
- Persistent `/etc/config/tr3600-fan` UCI settings, validated in the range
  30–110 °C and preserved by sysupgrade.
- Device image rule, RAM recovery FIT and package requirements.

Not yet proven on hardware in this repository:

- Cold-boot of this exact build and both Wi-Fi bands.
- A real A/B upgrade, power-loss rollback and fan acoustic behavior.
- First installation from the Cudy stock firmware. Use the vendor's
  intermediate-firmware/TFTP procedure for that step.

## Layout

```
upstream.conf                 pinned ImmortalWrt branch and commit
feeds.conf                    ImmortalWrt 25.12 feeds
configs/tr3600.config         defconfig fragment for the one device
patches/device/               TR3600 board and upgrade support
scripts/fetch-upstream.sh     clone, pin and patch the source tree
scripts/build.sh              configure and build the image
scripts/verify.sh             inspect and verify the produced images
.github/workflows/build.yml   reproducible CI build and Release
docs/                         design notes and hardware facts
```

## Build on Linux

Use a case-sensitive filesystem. WSL is suitable for local validation; Windows
is the source-of-record working tree.

```sh
sudo apt-get install -y build-essential clang flex bison g++ gawk \
  gcc-multilib g++-multilib gettext git libncurses-dev libssl-dev python3 \
  python3-setuptools python3-pyelftools rsync unzip zlib1g-dev file wget \
  curl libelf-dev swig subversion time xsltproc patch perl bzip2 xz-utils \
  zstd cpio util-linux device-tree-compiler u-boot-tools

bash scripts/fetch-upstream.sh "$HOME/immortalwrt-tr3600-build"
JOBS=4 bash scripts/build.sh "$HOME/immortalwrt-tr3600-build"
bash scripts/verify.sh "$HOME/immortalwrt-tr3600-build"
```

The build script copies the pinned config, runs `make defconfig`, rejects a
config that did not select all required options, downloads sources and builds.
It intentionally does not hide failures.

## GitHub Actions

`Build TR3600 firmware` runs on pushes touching device files and by manual
dispatch. It:

1. checks out this repository;
2. installs build dependencies;
3. fetches the exact ImmortalWrt commit from `upstream.conf`;
4. applies `patches/device/`;
5. builds and verifies the image;
6. uploads a workflow artifact;
7. creates a Release on `main`.

The artifact contains the sysupgrade image, RAM recovery FIT, manifest and
checksums. A workflow run does not flash your router.

## Flashing

- Keep the Cudy stock recovery procedure available before changing firmware.
- Replace the whole image through `sysupgrade`; do not write individual
  kernel/rootfs volumes by hand.
- The legacy Cudy TFTP recovery path is **not** this repository's RAM FIT.
- After a failed attempt, use the vendor recovery procedure and restore the
  matching TR3600 v1 firmware.

## Fan control

The fan has no tachometer. The only readable attribute is PWM duty.

```sh
uci set tr3600-fan.fan.low='55'
uci set tr3600-fan.fan.med='70'
uci set tr3600-fan.fan.high='85'
uci commit tr3600-fan
service tr3600-fan restart
```

`low`, `med` and `high` must be strictly increasing and within 30–110 °C.
`enabled=0` leaves the device-tree defaults in effect. Kernel `step_wise`
does not necessarily return the fan to 0 when the router cools down.

## Updating the base

`upstream.conf` is deliberately pinned. To rebase:

1. change `IMMORTALWRT_COMMIT`;
2. regenerate `patches/device/0001-tr3600-device-support.patch` against the
   new tree;
3. rebuild and rerun all verification;
4. only then publish a Release.

Do not silently follow a moving branch. The device DTS and UBI layout must be
validated against the exact kernel and U-Boot behavior in the pinned revision.

## License

The patch and build scripts are provided under GPL-2.0. ImmortalWrt components
keep their own licenses.
