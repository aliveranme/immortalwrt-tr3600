#!/usr/bin/env bash
# Build the TR3600 image from a fully patched ImmortalWrt source tree.
set -euo pipefail
cd "$(dirname "$0")/.."

root=${1:?usage: build.sh <source-tree>}
jobs=${JOBS:-$(nproc)}

root=$(cd "$root" && pwd)

for tool in fdtget dumpimage cpio xz; do
	command -v "$tool" >/dev/null || {
		echo "Missing host tool: $tool" >&2
		exit 1
	}
done

cp configs/tr3600.config "$root/.config"
make -C "$root" defconfig
for option in TARGET_mediatek_filogic_DEVICE_cudy_tr3600-v1 \
	TARGET_ROOTFS_INITRAMFS TARGET_ROOTFS_INITRAMFS_SEPARATE \
	TARGET_INITRAMFS_COMPRESSION_XZ TARGET_ROOTFS_SQUASHFS; do
	grep -Fxq "CONFIG_$option=y" "$root/.config" || {
		echo "Missing CONFIG_$option after defconfig" >&2
		exit 1
	}
done

# ImmortalWrt 25.12 builds with apk. Install every feed package so the
# selected device packages resolve against the feed indexes.
make -C "$root" -j"$jobs" prereq
"$root/scripts/feeds" update -a
"$root/scripts/feeds" install -a

make -C "$root" -j"$jobs" download
make -C "$root" -j"$jobs"
