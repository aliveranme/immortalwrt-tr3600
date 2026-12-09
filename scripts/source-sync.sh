#!/usr/bin/env bash
# Merge the pinned ImmortalWrt branch into the TR3600 source branch.
#
# Run this from a full clone of the source submodule (a shallow clone is
# unshallowed automatically, which downloads the upstream history).
# After a successful merge, commit the new submodule pointer in the parent
# repository:
#
#   git add source && git commit -m "source: merge ImmortalWrt <commit>"
set -euo pipefail
cd "$(dirname "$0")/.."
. ./upstream.conf

[ -d source/.git ] || {
	echo "source/ is not initialized: git submodule update --init --depth 1" >&2
	exit 1
}

if ! git -C source remote get-url upstream >/dev/null 2>&1; then
	git -C source remote add upstream "$IMMORTALWRT_REPO"
fi

if [ "$(git -C source rev-parse --is-shallow-repository)" = true ]; then
	echo "source/ is shallow; fetching full history before merging" >&2
	git -C source fetch --unshallow
fi

git -C source fetch upstream "$IMMORTALWRT_BRANCH"
git -C source fetch origin "+$SOURCE_BRANCH:refs/remotes/origin/$SOURCE_BRANCH"
git -C source checkout -B "$SOURCE_BRANCH" "origin/$SOURCE_BRANCH"

git -C source merge --no-ff "upstream/$IMMORTALWRT_BRANCH"

git -C source merge-base --is-ancestor "$IMMORTALWRT_COMMIT" HEAD || {
	echo "warning: $IMMORTALWRT_COMMIT is not an ancestor of the merge result" >&2
}

git -C source log --oneline -1
echo
echo "Next: review the merge, run scripts/build.sh, then commit the pointer:"
echo "  git add source && git commit -m 'source: merge ImmortalWrt $IMMORTALWRT_BRANCH'"
