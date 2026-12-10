#!/usr/bin/env bash
# Build the TR3600 image from the vendored ImmortalWrt source tree.
#
# usage: build.sh [source-tree]     (default: source)
#
# Environment:
#   JOBS          parallel jobs (default: nproc)
#   DL_DIR        download cache (default: <source-tree>/dl)
#   DOWNLOAD_TIMEOUT  seconds per download attempt (default: 3600)
#   FEEDS_MIRROR  optional prefix for https://github.com/ URLs, e.g.
#                 https://ghfast.top/ ; useful when GitHub is slow
#   ALLOW_DIRTY   1 to build with uncommitted changes in the source tree
set -euo pipefail
cd "$(dirname "$0")/.."

root=${1:-source}
[ -d "$root" ] || {
	echo "Source tree '$root' not found. Run: git submodule update --init --depth 1" >&2
	exit 1
}
root=$(cd "$root" && pwd)
jobs=${JOBS:-$(nproc)}
dl=${DL_DIR:-$root/dl}
mkdir -p "$dl"

for tool in fdtget dumpimage cpio xz; do
	command -v "$tool" >/dev/null || {
		echo "Missing host tool: $tool" >&2
		exit 1
	}
done

if [ -e "$root/.git" ] && [ "${ALLOW_DIRTY:-0}" != 1 ]; then
	if [ -n "$(git -C "$root" status --porcelain)" ]; then
		echo "Source tree has uncommitted changes; commit them or set ALLOW_DIRTY=1." >&2
		exit 1
	fi
fi

# Feeds must be updated and installed before the final defconfig: package
# selections such as CONFIG_PACKAGE_luci only resolve once the feed indexes
# exist.  Bootstrap a complete .config first so `make prereq` can resolve the
# target; then re-apply the requested selection before the final defconfig.
cp configs/tr3600.config "$root/.config"
make -C "$root" DL_DIR="$dl" defconfig

if [ -n "${FEEDS_MIRROR:-}" ]; then
	mirror=${FEEDS_MIRROR%/}
	sed "s#https://github.com/#$mirror/https://github.com/#g" \
		feeds.conf > "$root/feeds.conf"
else
	cp -f feeds.conf "$root/feeds.conf"
fi
mkdir -p "$root/feeds"
printf 'src-link tr3600 %s\n' "$(realpath --relative-to="$root/feeds" "$PWD/packages")" >> "$root/feeds.conf"

make -C "$root" -j"$jobs" DL_DIR="$dl" prereq
"$root/scripts/feeds" update -a
# Install the selected packages and their dependencies so defconfig scans
# only packages relevant to this image.
mapfile -t packages < <(sed -nE 's/^CONFIG_PACKAGE_([^=]+)=[ym]$/\1/p' configs/tr3600.config)
"$root/scripts/feeds" install "${packages[@]}"

cp configs/tr3600.config "$root/.config"
make -C "$root" DL_DIR="$dl" defconfig
for option in TARGET_mediatek_filogic_DEVICE_cudy_tr3600-v1 \
	TARGET_ROOTFS_INITRAMFS TARGET_ROOTFS_INITRAMFS_SEPARATE \
	TARGET_INITRAMFS_COMPRESSION_XZ TARGET_ROOTFS_SQUASHFS \
	PACKAGE_luci PACKAGE_luci-i18n-base-zh-cn \
	PACKAGE_luci-app-tr3600-mlo PACKAGE_luci-i18n-tr3600-mlo-zh-cn \
	PACKAGE_tr3600-packet-steering \
	PACKAGE_kmod-mt7990-firmware PACKAGE_kmod-mt7996e \
	DRIVER_11BE_SUPPORT WIFI_SCRIPTS_UCODE PACKAGE_wpad-openssl PACKAGE_iw-full \
	KERNEL_DEBUG_INFO KERNEL_DEBUG_INFO_BTF \
	PACKAGE_kmod-sched-core PACKAGE_kmod-sched-bpf PACKAGE_kmod-veth \
	PACKAGE_kmod-nft-queue \
	PACKAGE_kmod-dummy PACKAGE_kmod-inet-diag PACKAGE_kmod-nft-socket \
	PACKAGE_kmod-nft-tproxy PACKAGE_kmod-tun \
	PACKAGE_kmod-sched-cake PACKAGE_kmod-ifb PACKAGE_kmod-ipt-ipopt \
	PACKAGE_kmod-nft-compat; do
	grep -Fxq "CONFIG_$option=y" "$root/.config" || {
		echo "Missing CONFIG_$option after defconfig" >&2
		exit 1
	}
done
grep -Fxq '# CONFIG_KERNEL_DEBUG_INFO_REDUCED is not set' "$root/.config" || {
	echo 'BTF requires unreduced kernel debug information' >&2
	exit 1
}

download() {
	if command -v timeout >/dev/null 2>&1; then
		timeout --kill-after=30 "${DOWNLOAD_TIMEOUT:-3600}" \
			make -C "$root" -j"$jobs" DL_DIR="$dl" download
	else
		make -C "$root" -j"$jobs" DL_DIR="$dl" download
	fi
}

for attempt in 1 2 3; do
	if download; then
		break
	fi
	[ "$attempt" -lt 3 ] || {
		echo "download failed after $attempt attempts" >&2
		exit 1
	}
	echo "download attempt $attempt failed or timed out; retrying" >&2
	sleep 5
done

make -C "$root" -j"$jobs" DL_DIR="$dl"

# Extract the BTF embedded in the sysupgrade kernel, in sysfs format.
shopt -s nullglob
kernels=("$root"/build_dir/target-*/linux-mediatek_filogic/vmlinux.elf)
objcopy=("$root"/staging_dir/toolchain-*/bin/aarch64-openwrt-linux-musl-objcopy)
if [[ ${#kernels[@]} -ne 1 || ${#objcopy[@]} -ne 1 ]]; then
	echo 'Expected one TR3600 kernel ELF and one AArch64 objcopy' >&2
	exit 1
fi
out=$root/bin/targets/mediatek/filogic
btf=$(mktemp "$out/.vmlinux-btf.XXXXXX")
trap 'rm -f "$btf"' EXIT
"${objcopy[0]}" --only-section=.BTF -O binary "${kernels[0]}" "$btf"
if [[ ! -s $btf ]]; then
	echo 'The TR3600 kernel ELF has no BTF data' >&2
	exit 1
fi
chmod 644 "$btf"
mv -f -- "$btf" "$out/vmlinux-btf"
