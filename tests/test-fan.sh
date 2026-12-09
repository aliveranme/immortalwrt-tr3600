#!/usr/bin/env bash
# Verify the TR3600 fand thresholds and hysteresis against a fake sysfs.
set -eu
cd "$(dirname "$0")/.."

script=source/target/linux/mediatek/filogic/base-files/usr/bin/fand
[ -x "$script" ] || {
	echo "Missing $script" >&2
	exit 1
}

work=$(mktemp -d)
pid=
trap '[ -z "$pid" ] || kill "$pid" 2>/dev/null || true; rm -rf "$work"' EXIT

mkdir -p "$work/sys/thermal_zone0" "$work/sys/cooling_device0"
printf '0\n' > "$work/sys/thermal_zone0/temp"
printf '0\n' > "$work/sys/cooling_device0/cur_state"

# Inline the UCI values and drop logger calls; the fake sysfs supplies state.
sed -e "s|/sys/class/thermal|$work/sys|g" \
	-e 's|INTERVAL=5|INTERVAL=1|' \
	-e 's|^TRIP1=.*|TRIP1=70|' \
	-e 's|^TRIP2=.*|TRIP2=95|' \
	-e 's|^HYST=.*|HYST=15|' \
	-e 's|^[[:space:]]*logger .*|:|' "$script" > "$work/fand"
chmod +x "$work/fand"

"$work/fand" &
pid=$!

set_temp() { printf '%s\n' $(( $1 * 1000 )) > "$work/sys/thermal_zone0/temp"; }
state() { sed -n '1p' "$work/sys/cooling_device0/cur_state"; }

sleep 2
[ "$(state)" = 0 ] || { echo "initial state: expected 0, got $(state)" >&2; exit 1; }

set_temp 74
sleep 2
[ "$(state)" = 1 ] || { echo "74C: expected state 1, got $(state)" >&2; exit 1; }

set_temp 96
sleep 2
[ "$(state)" = 2 ] || { echo "96C: expected state 2, got $(state)" >&2; exit 1; }

set_temp 79
sleep 2
[ "$(state)" = 1 ] || { echo "79C: expected state 1, got $(state)" >&2; exit 1; }

set_temp 54
sleep 2
[ "$(state)" = 0 ] || { echo "54C: expected state 0, got $(state)" >&2; exit 1; }

printf 'PASS tr3600 fand thresholds and hysteresis\n'
