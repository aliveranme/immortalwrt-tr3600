#!/usr/bin/env bash
set -euo pipefail

tag=${1:?release tag required}
[[ $tag =~ ^tr3600-[A-Za-z0-9._-]+$ ]] || { echo "Invalid TR3600 release tag: $tag" >&2; exit 1; }

repo_url=https://cnb.cool/$GITHUB_REPOSITORY
prefix=immortalwrt-mediatek-filogic-cudy_tr3600-v1
files=("$prefix-squashfs-sysupgrade.bin" "$prefix-ram-recovery.itb" "$prefix.manifest"
	config.buildinfo vmlinux-btf)
assets=("${files[@]}" sha256sums)
expected=$(jq -cn --args '$ARGS.positional' "${assets[@]}")

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
printf 'Waiting for CNB release %s\n' "$tag"
until curl -fsSL --max-time 30 -H 'Accept: application/json' \
	"$repo_url/-/releases/tags/$tag" -o "$tmp/release.json" 2>/dev/null &&
	jq -e --arg tag "$tag" --argjson expected "$expected" '
		.tag_name == $tag and .draft == false and
		(($expected - [.assets[]?.name]) | length == 0)
	' "$tmp/release.json" >/dev/null; do
	if (( SECONDS >= 18000 )); then
		echo "CNB release $tag did not provide all expected files" >&2
		exit 1
	fi
	sleep 60
done

# Both remotes must resolve the release tag to the same project commit.
refs=$(git ls-remote --exit-code "$repo_url" "refs/tags/$tag" "refs/tags/$tag^{}")
commit=$(awk 'END { print $1 }' <<< "$refs")
if [[ $commit != "$(git rev-parse HEAD)" ]]; then
	echo "The CNB tag $tag points to $commit, which differs from GitHub" >&2
	exit 1
fi

cd "$tmp"
for asset in "${assets[@]}"; do
	curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 --max-time 300 \
		"$repo_url/-/releases/download/$tag/$asset" -o "$asset"
done
sha256sum -b -- "${files[@]}" | cmp - sha256sums

if gh release view "$tag" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
	gh release upload "$tag" --repo "$GITHUB_REPOSITORY" --clobber "${assets[@]}"
else
	gh release create "$tag" --repo "$GITHUB_REPOSITORY" --verify-tag \
		--title "ImmortalWrt TR3600 $tag" \
		--notes "Built and verified by CNB from commit $commit. [CNB release]($repo_url/-/releases/tag/$tag)" \
		"${assets[@]}"
fi
