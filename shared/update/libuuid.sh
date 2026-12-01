#!/usr/bin/env bash
# libuuid comes from util-linux. kernel.org keeps one directory per
# minor (v2.42/), holding util-linux-<ver>.tar.xz for each patch release.
. "$(dirname "$0")/../../scripts/update-lib.sh"

base=https://www.kernel.org/pub/linux/utils/util-linux
dir=$(pbs_latest_dir_index "$base/" '^v2\.[0-9]+/$')
fname=$(pbs_latest_dir_index "$base/$dir" '^util-linux-2\.[0-9]+(\.[0-9]+)?\.tar\.xz$')
ver=$(echo "$fname" | sed -E 's/^util-linux-(.*)\.tar\.xz$/\1/')
url="$base/$dir$fname"
sha=$(pbs_prefetch_sha256 "$url")
pbs_emit_update "$ver" "$url" "$sha"
