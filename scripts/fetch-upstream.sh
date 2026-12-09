#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
project=$(pwd -P)

. ./upstream.conf

repo=${1:?usage: fetch-upstream.sh <destination>}
rm -rf "$repo"
git clone --filter=blob:none --no-checkout "$IMMORTALWRT_REPO" "$repo"
git -C "$repo" fetch --depth=1 origin "$IMMORTALWRT_COMMIT"
git -C "$repo" checkout --detach "$IMMORTALWRT_COMMIT"

test "$(git -C "$repo" rev-parse HEAD)" = "$IMMORTALWRT_COMMIT"
cp feeds.conf "$repo/feeds.conf"
git -C "$repo" apply --index "$project/patches/device/0001-tr3600-device-support.patch"
printf '%s\n' \
	"revision: $(git -C "$repo" rev-parse HEAD)" \
	"base: $IMMORTALWRT_BRANCH/$IMMORTALWRT_COMMIT"
