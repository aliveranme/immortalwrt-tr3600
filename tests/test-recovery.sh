#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
src=$PWD/source
root=$tmp/root
mkdir -p "$root"/{bin,sbin,usr/sbin,lib/upgrade}
cp "$src/target/linux/generic/other-files/init" "$root/init"
cp "$src/target/linux/mediatek/filogic/base-files/lib/upgrade/cudy-tr3600.sh" "$root/lib/upgrade/"
for tool in bin/busybox sbin/init sbin/sysupgrade usr/sbin/{ubinfo,ubiupdatevol,ubirsvol,fw_printenv}; do
	printf '#!/bin/sh\nexit 0\n' > "$root/$tool"
	chmod 755 "$root/$tool"
done
chmod 755 "$root/init"
ln -s busybox "$root/bin/sh"
ln -s fw_printenv "$root/usr/sbin/fw_setenv"
printf '/dts-v1/; / { compatible = "cudy,tr3600-v1"; };\n' |
	dtc -I dts -O dtb -o "$tmp/board.dtb"
{ head -c 56 /dev/zero; printf 'ARMd'; } | xz --format=lzma > "$tmp/kernel.lzma"

make_fit() {
	(cd "$root" && find . | cpio --quiet -o -H newc | xz --check=crc32) > "$tmp/initrd.xz"
	sh "$src/scripts/mkits.sh" -A arm64 -C lzma -a 0x40000000 -e 0x40000000 -c config-1 \
		-v test -k "$tmp/kernel.lzma" -d "$tmp/board.dtb" -i "$tmp/initrd.xz" -o "$tmp/image.its"
	mkimage -f "$tmp/image.its" "$tmp/image.itb" >/dev/null
}

expect_failure() {
	make_fit
	if bash tests/check-recovery.sh "$tmp/image.itb" > "$tmp/check.log" 2>&1; then
		echo "Unexpected success: $1" >&2
		exit 1
	fi
	grep -F "$1" "$tmp/check.log"
}

make_fit
bash tests/check-recovery.sh "$tmp/image.itb"
mv "$root/usr/sbin/ubinfo" "$tmp/ubinfo"
expect_failure 'missing /usr/sbin/ubinfo'
mv "$tmp/ubinfo" "$root/usr/sbin/ubinfo"
chmod 644 "$root/sbin/sysupgrade"
expect_failure 'non-executable /sbin/sysupgrade'
chmod 755 "$root/sbin/sysupgrade"
ln -sfn missing "$root/usr/sbin/fw_setenv"
expect_failure 'unexpected link /usr/sbin/fw_setenv -> missing'
ln -sfn fw_printenv "$root/usr/sbin/fw_setenv"
: > "$root/usr/sbin/ubirsvol"
expect_failure 'empty or unreadable /usr/sbin/ubirsvol'
cp "$root/usr/sbin/ubinfo" "$root/usr/sbin/ubirsvol"
fdtput -t s "$tmp/board.dtb" / compatible other,board
expect_failure 'unexpected board: other,board'
fdtput -t s "$tmp/board.dtb" / compatible cudy,tr3600-v1
head -c 64 /dev/zero | xz --format=lzma > "$tmp/kernel.lzma"
expect_failure 'invalid ARM64 Linux Image header'
