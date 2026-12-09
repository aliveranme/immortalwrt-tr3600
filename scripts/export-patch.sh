#!/usr/bin/env bash
# Export the TR3600 source commits as mail patches for upstream review.
#
# usage: export-patch.sh [output-dir]   (default: dist)
set -euo pipefail
cd "$(dirname "$0")/.."
. ./upstream.conf

out=${1:-dist}
mkdir -p "$out"
out=$(cd "$out" && pwd)

# The base commit is the parent of the first device commit.  A shallow
# submodule clone does not have it, so fetch just that commit.
git -C source fetch --depth=1 origin "$IMMORTALWRT_COMMIT" >/dev/null 2>&1 || true
git -C source cat-file -e "$IMMORTALWRT_COMMIT^{commit}" || {
	echo "Base commit $IMMORTALWRT_COMMIT is not available in source/" >&2
	exit 1
}

(
	cd source
	git format-patch --no-signature --zero-commit \
		--subject-prefix='PATCH' -o "$out" \
		"$IMMORTALWRT_COMMIT..$SOURCE_BRANCH"
)
