#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

root=${1:-source}
[ -d "$root" ] || {
	echo "Source tree '$root' not found. Run: git submodule update --init --depth 1" >&2
	exit 1
}
host=$root/staging_dir/host/bin
src=$root/target/linux/mediatek/filogic/base-files
out=$root/bin/targets/mediatek/filogic
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

shopt -s nullglob
images=("$out"/*-cudy_tr3600-v1-squashfs-sysupgrade.bin)
recovery=("$out"/*-cudy_tr3600-v1-ram-recovery.itb)
manifests=("$out"/*.manifest)
[[ ${#images[@]} -eq 1 && -s ${images[0]} ]]
[[ ${#recovery[@]} -eq 1 && -s ${recovery[0]} ]]
[[ ${#manifests[@]} -eq 1 && -s ${manifests[0]} ]]
cmp "${recovery[0]}" "${recovery[0]%-ram-recovery.itb}-initramfs-kernel.bin"

image=${images[0]}
"$host/fwtool" -i "$tmp/meta.json" "$image"
python3 - "$tmp/meta.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
v = m["version"]
assert (v["target"], v["board"]) == ("mediatek/filogic", "cudy_tr3600-v1"), v
assert {"cudy,tr3600-v1", "R126"} <= set(m["supported_devices"])
PY

dir=sysupgrade-cudy_tr3600-v1
[[ $(tar xOf "$image" "$dir/CONTROL") == BOARD=cudy_tr3600-v1 ]]
tar xOf "$image" "$dir/kernel" > "$tmp/kernel"
tar xOf "$image" "$dir/root" > "$tmp/root"

conf=$("$host/fdtget" "$tmp/kernel" /configurations default)
node=$("$host/fdtget" "$tmp/kernel" "/configurations/$conf" fdt)
"$host/fdtget" -l "$tmp/kernel" /images > "$tmp/nodes"
index=$(awk -v n="$node" '$0 == n {print NR-1; found=1} END {exit !found}' "$tmp/nodes")
"$host/dumpimage" -T flat_dt -p "$index" -o "$tmp/board.dtb" "$tmp/kernel" >/dev/null
[[ " $("$host/fdtget" -t s "$tmp/board.dtb" / compatible) " == *" cudy,tr3600-v1 "* ]]

levels=$("$host/fdtget" -t i "$tmp/board.dtb" /pwm-fan cooling-levels | tr '\n' ' ')
[[ $levels == "0 128 192 255 " ]]
for pair in active-low:55000 active-med:70000 active-high:85000 active-hot:117000; do
	trip=${pair%:*}
	value=${pair##*:}
	got=$("$host/fdtget" -t i "$tmp/board.dtb" \
		"/thermal-zones/cpu-thermal/trips/$trip" temperature) || {
		echo "Missing thermal trip: $trip" >&2
		exit 1
	}
	[ "$got" = "$value" ] || {
		echo "Trip $trip: expected $value, got $got" >&2
		exit 1
	}
done

for file in lib/upgrade/cudy-tr3600.sh lib/upgrade/platform.sh \
	lib/preinit/79_cudy_tr3600_overlay lib/preinit/81_cudy_tr3600_owner \
	etc/board.d/01_leds etc/board.d/02_network \
	etc/init.d/tr3600-fan etc/config/tr3600-fan \
	lib/upgrade/keep.d/tr3600-fan; do
	"$host/unsquashfs4" -cat "$tmp/root" "$file" | cmp "$src/$file" -
done
"$host/unsquashfs4" -cat "$tmp/root" lib/preinit/05_set_preinit_iface |
	cmp "$root/target/linux/mediatek/base-files/lib/preinit/05_set_preinit_iface" -
"$host/unsquashfs4" -ll "$tmp/root" | grep -Fq 'etc/rc.d/S95tr3600-fan' || {
	echo "tr3600-fan is not enabled in /etc/rc.d" >&2
	exit 1
}

for artifact in "$image" "${recovery[0]}"; do
	grep -Fq " ${artifact##*/} " <<<" $(cat "$out/sha256sums") " || {
		echo "checksum entry missing for ${artifact##*/}" >&2
		exit 1
	}
done
for package in mt7987-2p5g-phy-firmware kmod-mt7990-firmware kmod-mt7996e \
	kmod-hwmon-pwmfan kmod-usb3 luci luci-i18n-base-zh-cn; do
	grep -Eq "^${package}([[:space:]]|$)" "${manifests[0]}"
done
(cd "$out" && sha256sum -c sha256sums --ignore-missing)
printf 'Verified %s and %s\n' "${image##*/}" "${recovery[0]##*/}"
