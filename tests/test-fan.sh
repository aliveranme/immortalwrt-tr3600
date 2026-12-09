#!/usr/bin/env bash
# Exercise tr3600-fan against a fake upstream thermal zone; no hardware access.
set -eu
cd "$(dirname "$0")/.."

script=source/target/linux/mediatek/filogic/base-files/etc/init.d/tr3600-fan
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/sys/thermal_zone0" "$work/tmp/sysinfo" "$work/config"
printf 'cudy,tr3600-v1\n' > "$work/tmp/sysinfo/board_name"
zone=$work/sys/thermal_zone0
echo cpu-thermal > "$zone/type"

# Upstream mt7987.dtsi order: crit, hot, active-hot (CPU throttle),
# active-high (fan 3), active-med (fan 2), active-low (fan 1).
set_trip() {
	printf '%s\n' "$2" > "$zone/trip_point_$1_temp"
	printf '2000\n' > "$zone/trip_point_$1_hyst"
	printf '%s\n' "$3" > "$zone/trip_point_$1_type"
}
set_trip 0 125000 critical
set_trip 1 120000 hot
set_trip 2 117000 active
set_trip 3 85000 active
set_trip 4 70000 active
set_trip 5 55000 active

sed -e "s|/sys/class/thermal|$work/sys|" \
	-e "s|/tmp/sysinfo|$work/tmp/sysinfo|" \
	"$script" > "$work/bin-fan"

cat > "$work/lib.sh" <<'EOF'
config_load() {
	. "$TR3600_FAN_CONFIG"
}

config_get_bool() {
	eval "$1=\${enabled:-1}"
}

config_get() {
	eval "$1=\${$3:-\$4}"
}
EOF

run() {
	(
		. "$work/lib.sh"
		. "$work/bin-fan"
		"$1"
	)
}

write_config() {
	printf 'enabled=%s\nlow=%s\nmed=%s\nhigh=%s\n' "$1" "$2" "$3" "$4" > "$work/config/fan"
}

assert_trip() {
	[ "$(cat "$zone/trip_point_$1_temp")" = "$2" ] || {
		echo "trip_point_$1_temp: expected $2, got $(cat "$zone/trip_point_$1_temp")" >&2
		exit 1
	}
}

# Defaults must land on the three fan trips and leave CPU throttling alone.
write_config 1 55 70 85
TR3600_FAN_CONFIG=$work/config/fan run start_service
assert_trip 5 55000
assert_trip 4 70000
assert_trip 3 85000
assert_trip 2 117000

# Custom values must still target the fan trips by temperature.
write_config 1 50 65 80
TR3600_FAN_CONFIG=$work/config/fan run start_service
assert_trip 5 50000
assert_trip 4 65000
assert_trip 3 80000
assert_trip 2 117000

# disabled=0 leaves the device-tree values untouched.
write_config 0 30 40 50
TR3600_FAN_CONFIG=$work/config/fan run start_service
assert_trip 5 50000
assert_trip 4 65000
assert_trip 3 80000

# Ordering and range validation must not write anything.
write_config 1 80 70 90
if TR3600_FAN_CONFIG=$work/config/fan run start_service 2>/dev/null; then
	echo "out-of-order temperatures were accepted" >&2
	exit 1
fi
assert_trip 5 50000
assert_trip 4 65000
assert_trip 3 80000

write_config 1 20 70 90
if TR3600_FAN_CONFIG=$work/config/fan run start_service 2>/dev/null; then
	echo "out-of-range temperature was accepted" >&2
	exit 1
fi

printf 'PASS tr3600-fan fan-trip selection, defaults, disable, ordering, range\n'
