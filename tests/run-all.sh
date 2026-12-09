#!/usr/bin/env bash
# Run the source-level TR3600 regression tests.  Requires source/ to be
# initialized and the host tools from scripts/build.sh (dtc, mkimage, cpio,
# xz, fdtget, fdtput, dumpimage).
set -euo pipefail
cd "$(dirname "$0")"

for t in test-preinit.sh test-fan.sh test-upgrade.sh test-recovery.sh; do
	printf '== %s\n' "$t"
	bash "$t"
done
