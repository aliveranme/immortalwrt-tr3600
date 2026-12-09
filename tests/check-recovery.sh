#!/usr/bin/env bash
set -euo pipefail
fit=${1:?Usage: bash tests/check-recovery.sh path/to/ram-recovery.itb}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fail() { echo "TR3600 recovery: $*" >&2; exit 1; }
configuration=$(fdtget "$fit" /configurations default)
nodes=$(fdtget -l "$fit" /images)
for property in kernel fdt ramdisk; do
	node=$(fdtget "$fit" "/configurations/$configuration" "$property")
	type=$property
	[[ $property != fdt ]] || type=flat_dt
	[[ $(fdtget "$fit" "/images/$node" type) == "$type" ]] || fail "unexpected $property type"
	[[ $(fdtget "$fit" "/images/$node" arch) == arm64 ]] || fail "unexpected $property architecture"
	index=$(awk -v node="$node" '$0 == node { print NR-1; found=1 } END { exit !found }' <<< "$nodes")
	dumpimage -T flat_dt -p "$index" -o "$tmp/$property" "$fit" >/dev/null
	[[ -s $tmp/$property ]] || fail "empty $property"
done

kernel_node=$(fdtget "$fit" "/configurations/$configuration" kernel)
[[ $(fdtget "$fit" "/images/$kernel_node" compression) == lzma ]] || fail "unexpected kernel compression"
xz --format=lzma -dc "$tmp/kernel" > "$tmp/Image"
[[ $(od -An -j56 -N4 -tx1 "$tmp/Image" | tr -d ' \n') == 41524d64 ]] || fail "invalid ARM64 Linux Image header"
compatible=$(fdtget -t s "$tmp/fdt" / compatible)
[[ " $compatible " == *" cudy,tr3600-v1 "* ]] || fail "unexpected board: $compatible"
xz -dc "$tmp/ramdisk" > "$tmp/initrd.cpio"
LC_ALL=C cpio -itv --numeric-uid-gid --quiet < "$tmp/initrd.cpio" |
	awk '{sub(/^\.\//, "", $9); print $9, $1, $5, $11}' > "$tmp/files"
for member in init bin/busybox bin/sh sbin/init sbin/sysupgrade usr/sbin/ubinfo \
	usr/sbin/ubiupdatevol usr/sbin/ubirsvol usr/sbin/fw_printenv usr/sbin/fw_setenv lib/upgrade/cudy-tr3600.sh; do
	read -r mode size target <<< "$(awk -v name="$member" '$1 == name {print $2, $3, $4}' "$tmp/files")"
	[[ -n $mode ]] || fail "missing /$member in ramdisk"
	if [[ $mode == l* ]]; then
		case "$member:$target" in
			bin/sh:busybox|bin/sh:/bin/busybox|usr/sbin/fw_setenv:fw_printenv|usr/sbin/fw_setenv:/usr/sbin/fw_printenv) continue ;;
		esac
		fail "unexpected link /$member -> $target"
	fi
	[[ $mode == -r* && $size -gt 0 ]] || fail "empty or unreadable /$member"
	[[ $member == lib/upgrade/cudy-tr3600.sh || ${mode:3:1} == x ]] || fail "non-executable /$member"
done
cpio -i --to-stdout --quiet 'init' './init' < "$tmp/initrd.cpio" > "$tmp/init"
grep -Fxq 'export INITRAMFS=1' "$tmp/init" || fail "missing RAM boot entry point in /init"
printf 'Verified %s for Cudy TR3600 v1\n' "$fit"
