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
bash tests/check-recovery.sh "${recovery[0]}"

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

conf=$(fdtget "$tmp/kernel" /configurations default)
node=$(fdtget "$tmp/kernel" "/configurations/$conf" fdt)
fdtget -l "$tmp/kernel" /images > "$tmp/nodes"
index=$(awk -v n="$node" '$0 == n {print NR-1; found=1} END {exit !found}' "$tmp/nodes")
board_dtb=$tmp/board.dtb
dumpimage -T flat_dt -p "$index" -o "$board_dtb" "$tmp/kernel" >/dev/null

check_dtb_property() {
	local type=$1 path=$2 property=$3 expected=$4 actual
	actual=$(fdtget -t "$type" "$board_dtb" "$path" "$property")
	[[ $actual == "$expected" ]] || {
		printf 'DTB %s %s: expected %s, got %s\n' "$path" "$property" "$expected" "$actual" >&2
		exit 1
	}
}

check_dtb_property s / model 'Cudy TR3600 v1'
check_dtb_property s / compatible 'cudy,tr3600-v1 mediatek,mt7987b mediatek,mt7987'
cpu_nodes=$(fdtget -l "$board_dtb" /cpus | awk '/^cpu@/ {print}')
[[ $cpu_nodes == $'cpu@0\ncpu@1' ]] || {
	echo "Expected two CPU nodes for MT7987B, found: $cpu_nodes" >&2
	exit 1
}
check_dtb_property x /memory reg '0 40000000 0 20000000'
check_dtb_property s /soc/ethernet@15100000/mdio-bus/phy@1 compatible \
	ethernet-phy-ieee802.3-c45
check_dtb_property x /gpio-keys-polled/button-mode linux,code 100
check_dtb_property x /gpio-keys-polled/button-reset linux,code 198
pwm_phandle=$(fdtget -t x "$board_dtb" /soc/pwm@10048000 phandle)
check_dtb_property x /pwm-fan pwms "$pwm_phandle 0 c350"

check_dtb_property i /pwm-fan cooling-levels '0 128 255'
for pair in active-hot:117000; do
	trip=${pair%:*}
	value=${pair##*:}
	check_dtb_property i "/thermal-zones/cpu-thermal/trips/$trip" temperature "$value"
done

for file in lib/upgrade/cudy-tr3600.sh lib/upgrade/platform.sh \
	lib/preinit/79_cudy_tr3600_overlay lib/preinit/81_cudy_tr3600_owner \
	etc/board.d/01_leds etc/board.d/02_network \
	etc/init.d/fan etc/config/fan usr/bin/fand \
	lib/upgrade/keep.d/fan; do
	"$host/unsquashfs4" -cat "$tmp/root" "$file" | cmp "$src/$file" -
done
"$host/unsquashfs4" -cat "$tmp/root" lib/preinit/05_set_preinit_iface |
	cmp "$root/target/linux/mediatek/base-files/lib/preinit/05_set_preinit_iface" -
"$host/unsquashfs4" -ll "$tmp/root" etc/rc.d/S99fan > "$tmp/fan-link"
grep -Fq 'etc/rc.d/S99fan -> ../init.d/fan' "$tmp/fan-link" || {
	echo "fan is not enabled in /etc/rc.d" >&2
	exit 1
}

"$host/unsquashfs4" -cat "$tmp/root" lib/netifd/wireless/mac80211.sh |
	cmp "$root/package/network/config/wifi-scripts/files-ucode/lib/netifd/wireless/mac80211.sh" -
"$host/unsquashfs4" -cat "$tmp/root" usr/libexec/platform/packet-steering.sh |
	cmp packages/tr3600-packet-steering/files/packet-steering.sh -
for file in usr/share/rpcd/ucode/tr3600-wifi7 \
	usr/share/rpcd/acl.d/luci-app-tr3600-mlo.json \
	usr/share/luci/menu.d/luci-app-tr3600-mlo.json \
	usr/lib/lua/luci/i18n/tr3600-mlo.zh-cn.lmo \
	www/luci-static/resources/view/network/wireless-mlo.js; do
	"$host/unsquashfs4" -cat "$tmp/root" "$file" > "$tmp/packaged-file"
	test -s "$tmp/packaged-file"
done

for artifact in "$image" "${recovery[0]}" "${manifests[0]}"; do
	awk -v name="${artifact##*/}" 'substr($0, 67) == name {found=1} END {exit !found}' \
		"$out/sha256sums" || {
		echo "checksum entry missing for ${artifact##*/}" >&2
		exit 1
	}
done
for package in mt7987-2p5g-phy-firmware kmod-mt7990-firmware kmod-mt7996e \
	kmod-hwmon-pwmfan kmod-usb3 kmod-usb-storage kmod-usb-storage-uas \
	kmod-fs-vfat kmod-fs-exfat kmod-fs-ntfs3 block-mount usbutils ethtool \
	pciutils luci luci-i18n-base-zh-cn wpad-openssl wifi-scripts iw-full \
	luci-app-tr3600-mlo luci-i18n-tr3600-mlo-zh-cn tr3600-packet-steering \
	kmod-sched-core kmod-sched-bpf kmod-veth kmod-nft-queue \
	kmod-dummy kmod-inet-diag kmod-nft-socket kmod-nft-tproxy kmod-tun \
	kmod-sched-cake kmod-ifb kmod-ipt-ipopt kmod-nft-compat; do
	grep -Eq "^${package}([[:space:]]|$)" "${manifests[0]}" || {
		echo "Missing package in firmware: $package" >&2
		exit 1
	}
done
python3 - "$out/vmlinux-btf" <<'PY'
import os
import struct
import sys

layout = struct.Struct('<HBBIIIII')
with open(sys.argv[1], 'rb') as btf:
    header = btf.read(layout.size)
    size = os.fstat(btf.fileno()).st_size
if len(header) != layout.size:
    sys.exit('Incomplete vmlinux-btf header')
magic, version, _, header_size, type_offset, type_size, strings_offset, strings_size = layout.unpack(header)
if (magic != 0xEB9F or version != 1 or header_size < layout.size or
        not type_size or not strings_size or type_offset + type_size > strings_offset or
        header_size + strings_offset + strings_size != size):
    sys.exit('Invalid vmlinux-btf data')
PY
(cd "$out" && sha256sum -c sha256sums --ignore-missing)

if [[ $# -eq 2 ]]; then
	release=$2
	files=("$image" "${recovery[0]}" "${manifests[0]}" "$out/config.buildinfo" "$out/vmlinux-btf")
	mkdir -p "$release"
	cp -- "${files[@]}" "$release/"
	(cd "$release" && sha256sum -b -- "${files[@]##*/}" > sha256sums)
fi
printf 'Verified %s and %s\n' "${image##*/}" "${recovery[0]##*/}"
