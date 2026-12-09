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

# A submodule checkout is shallow and detached.  Deepen it so the three
# device commits and their base are present, then export HEAD (the pinned
# commit) or the local SOURCE_BRANCH when it exists.
git -C source fetch --deepen=32 origin >/dev/null 2>&1 || true
git -C source cat-file -e "$IMMORTALWRT_COMMIT^{commit}" 2>/dev/null ||
	git -C source fetch --depth=1 origin "$IMMORTALWRT_COMMIT" >/dev/null 2>&1 || true
git -C source cat-file -e "$IMMORTALWRT_COMMIT^{commit}" || {
	echo "Base commit $IMMORTALWRT_COMMIT is not available in source/" >&2
	exit 1
}

ref=$SOURCE_BRANCH
git -C source rev-parse --verify "refs/heads/$ref" >/dev/null 2>&1 || ref=HEAD

(
	cd source
	git format-patch --no-signature --zero-commit \
		--subject-prefix='PATCH' -o "$out" \
		"$IMMORTALWRT_COMMIT..$ref"
)
